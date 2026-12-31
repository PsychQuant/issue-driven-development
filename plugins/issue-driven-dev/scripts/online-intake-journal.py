#!/usr/bin/env python3
"""Local, durable one-shot intake reservation for an explicitly approved request.

This is a coordination primitive, not the GitHub adapter or a permission gate.
Only the winning reservation may be handed to the existing canonical egress
and create gates; no external request is made here. An unknown result is never
replayed simply because a lookup returned no issue. A host must persist the
journal identity and use the same durable local directory on every restart.
"""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import secrets
import sqlite3
import stat
import sys

sys.dont_write_bytecode = True
SPEC = importlib.util.spec_from_file_location("online_runtime", Path(__file__).with_name("online-runtime.py"))
contract = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(contract)
DB = "intake.sqlite3"
SCHEMA = 1  # JSON contract
DB_SCHEMA = 2  # native numeric creation receipt; old DBs need reconciliation


def blocked(reason, status="blocked", issue=None, reserved=False, journal_id=None):
    result = {"schema_version": SCHEMA, "status": status, "blockers": [reason] if reason else [],
              "issue": issue, "dispatch_reserved": reserved, "create_authorized": False, "verified": False}
    if journal_id is not None:
        result["journal_id"] = journal_id
    return result


def private_directory(path):
    # The host config chooses a dedicated owner-private, persistent local
    # directory. Do not follow the final symlink or create arbitrary paths.
    path = Path(path)
    if not path.is_absolute() or path.is_symlink():
        raise ValueError("journal directory must be a private absolute directory")
    path = path.resolve(strict=True)
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    st = os.fstat(fd)
    if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.geteuid() or st.st_mode & 0o077:
        os.close(fd)
        raise ValueError("journal directory must be private")
    return path, fd


def private_file(fd, name, *, optional=False):
    try:
        st = os.stat(name, dir_fd=fd, follow_symlinks=False)
    except FileNotFoundError:
        if optional:
            return
        raise
    if (not stat.S_ISREG(st.st_mode) or st.st_uid != os.geteuid()
            or st.st_mode & 0o077 or st.st_nlink != 1):
        raise ValueError("unsafe journal file")


def connection(path, fd, filename=DB):
    private_file(fd, filename)
    private_file(fd, filename + "-journal", optional=True)
    # Only rollback journaling is used; an unexpected WAL/SHM is a different
    # database state, not a fresh ledger.
    for name in (filename + "-wal", filename + "-shm"):
        try:
            os.stat(name, dir_fd=fd, follow_symlinks=False)
        except FileNotFoundError:
            continue
        raise ValueError("unexpected journal sidecar")
    # mode=rw prevents SQLite from silently initializing a missing ledger.
    db = sqlite3.connect((path / filename).as_uri() + "?mode=rw", uri=True,
                         isolation_level=None, timeout=10)
    try:
        db.execute("PRAGMA synchronous=FULL")
        if db.execute("PRAGMA journal_mode").fetchone()[0] != "delete":
            raise ValueError("unexpected database journal mode")
    except Exception:
        db.close()
        raise
    return db


def initialize(path, fd):
    # A distinct initialization operation must occur once, before the host
    # accepts any request. Never replace an existing or unknown journal.
    f = os.open(DB, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW, 0o600, dir_fd=fd)
    os.close(f)
    identity = secrets.token_hex(32)
    db = connection(path, fd)
    try:
        db.execute("BEGIN IMMEDIATE")
        db.execute("CREATE TABLE metadata (id INTEGER PRIMARY KEY CHECK(id=1), journal_id TEXT NOT NULL)")
        db.execute("INSERT INTO metadata VALUES (1, ?)", (identity,))
        db.execute("CREATE TABLE requests (request_id TEXT PRIMARY KEY, repo TEXT NOT NULL, "
                   "payload TEXT NOT NULL, state TEXT NOT NULL CHECK(state IN ('outcome-unknown','bound')), "
                   "issue INTEGER, repo_id INTEGER, writer_id INTEGER, issue_id INTEGER, "
                   "CHECK((state='bound' AND issue IS NOT NULL AND typeof(issue)='integer' AND issue>0) "
                   "OR (state='outcome-unknown' AND issue IS NULL)), "
                   "CHECK((repo_id IS NULL AND writer_id IS NULL AND issue_id IS NULL) OR "
                   "(repo_id IS NOT NULL AND typeof(repo_id)='integer' AND repo_id>0 "
                   "AND writer_id IS NOT NULL AND typeof(writer_id)='integer' AND writer_id>0 "
                   "AND ((state='bound' AND issue_id IS NOT NULL AND typeof(issue_id)='integer' AND issue_id>0) "
                   "OR (state='outcome-unknown' AND issue_id IS NULL)))))")
        db.execute(f"PRAGMA user_version={DB_SCHEMA}")
        db.execute("COMMIT")
        os.fsync(fd)
    finally:
        db.close()
    return blocked(None, "initialized", journal_id=identity), 0


def claim(path, fd, journal_id, packet, *, positive_receipt=False, require_existing=False):
    # The pure contract validates exact approval plus trusted lookup observations.
    # No unapproved, ambiguous, closed or mismatched request creates a reservation.
    contract.digest(journal_id)
    decision, code = contract.intake(packet)
    if code:
        out = blocked(None)
        out["blockers"] = decision["blockers"]
        return out, code

    req = packet["request_id"]
    # GitHub repository names are case-insensitive. Keep the original payload
    # immutable; a request ID cannot be reused for a different repository.
    repo = packet["repo"].lower()
    payload = packet["payload_sha256"]
    found = decision["issue"]
    observed = packet["lookup"].get("native_identity")
    identities = (observed["repo_id"], observed["writer_id"], observed["issue_id"]) if observed is not None else (None, None, None)
    if positive_receipt and (observed is None or found is None):
        return blocked("invalid_positive_receipt"), 3
    db = connection(path, fd)
    try:
        # A single transaction is the local multi-process claim boundary. It
        # serializes contenders even if both saw lookup:none before locking.
        db.execute("BEGIN IMMEDIATE")
        ident = db.execute("SELECT journal_id FROM metadata WHERE id=1").fetchone()
        if db.execute("PRAGMA user_version").fetchone()[0] != DB_SCHEMA or ident != (journal_id,):
            return blocked("journal_identity"), 3
        row = db.execute("SELECT repo, payload, state, issue, repo_id, writer_id, issue_id FROM requests WHERE request_id=?", (req,)).fetchone()
        if (positive_receipt or require_existing) and row is None:
            # Reconciliation must have a reservation. Never invent a
            # dispatch history or reserve again after entering egress.
            return blocked("missing_reservation"), 3
        if row is not None:
            if row[:2] != (repo, payload):
                return blocked("request_identity"), 3
            if row[2] == "bound":
                if type(row[3]) is not int or row[3] <= 0:
                    return blocked("invalid_record"), 3
            elif row[2] != "outcome-unknown" or row[3] is not None:
                return blocked("invalid_record"), 3
            if row[4:] != (None, None, None):
                if any(type(x) is not int or x <= 0 for x in row[4:6]):
                    return blocked("invalid_record"), 3
                if row[2] == "bound":
                    if type(row[6]) is not int or row[6] <= 0:
                        return blocked("invalid_record"), 3
                elif row[6] is not None:
                    return blocked("invalid_record"), 3
            # Never bind to a new actor/repository after a reservation or
            # silently downgrade to a number-only receipt. A legacy row
            # cannot be upgraded from a later lookup alone either.
            if row[4:6] != identities[:2]:
                return blocked("native_identity"), 3
            if row[2] == "bound" and row[6] != identities[2]:
                return blocked("bound_native_issue"), 3
        if row is not None and row[2] == "bound":
            # The next worker must still re-read the exact open issue and its
            # immutable creation receipt, not treat this journal as approval.
            if found != row[3]:
                return blocked("bound_readback"), 3
            return blocked(None, "receipt-recorded" if positive_receipt else "resume-existing", found), 0
        if found is not None:
            if row is None:
                db.execute("INSERT INTO requests VALUES (?, ?, ?, 'bound', ?, ?, ?, ?)",
                           (req, repo, payload, found, *identities))
            else:
                db.execute("UPDATE requests SET state='bound', issue=?, issue_id=? WHERE request_id=?",
                           (found, identities[2], req))
            outcome = blocked(None, "receipt-recorded" if positive_receipt else "resume-existing", found)
        elif row is not None:
            # It is unknowable whether a previous gate/POST ran or the server
            # accepted it. Even an empty, fresh lookup cannot authorize replay.
            return blocked("reservation_pending", "await-readback"), 3
        else:
            # Commit the unknown outcome BEFORE anyone sends a gated POST.
            db.execute("INSERT INTO requests VALUES (?, ?, ?, 'outcome-unknown', NULL, ?, ?, NULL)",
                       (req, repo, payload, *identities[:2]))
            outcome = blocked(None, "reserved-once", reserved=True)
        db.execute("COMMIT")
        # Do not publish the reservation to a worker until the durable state
        # and directory metadata have been flushed. Failure leaves a pending
        # reservation, not a new create candidate.
        os.fsync(fd)
        return outcome, 0
    finally:
        db.close()


def record_positive(path, fd, journal_id, packet):
    """Persist the original actual egress response before a fresh readback.

    Caller must obtain this packet directly from the fixed canonical create
    transport, not from a user note, marker, or reconstructed mutable issue.
    This records identity only: it does not certify uniqueness or grant resume.
    """
    contract.object_fields(packet, ("schema_version", "repo", "request_id", "payload_sha256",
                                    "approval", "receipt"))
    receipt = packet["receipt"]
    contract.object_fields(receipt, ("schema_version", "status", "repo", "request_id",
                                     "payload_sha256", "issue", "issue_state", "native_identity", "url"))
    contract.version(receipt["schema_version"])
    repo = contract.repo_name(packet["repo"])
    number = contract.positive_int(receipt["issue"])
    if (receipt["status"] != "created" or receipt["issue_state"] != "open"
            or receipt["repo"] != repo or receipt["request_id"] != packet["request_id"]
            or receipt["payload_sha256"] != packet["payload_sha256"]
            or not isinstance(receipt["url"], str)
            or receipt["url"].lower() != f"https://github.com/{repo}/issues/{number}".lower()):
        return blocked("invalid_positive_receipt"), 3
    # Reuse the exact-payload/native identity validator; this internal form
    # does not assert that a scan of all issues has returned a unique match.
    observation = {k: receipt[k] for k in ("repo", "request_id", "payload_sha256", "issue",
                                           "issue_state", "native_identity")}
    observation["status"] = "unique"
    ledger_packet = {k: packet[k] for k in ("schema_version", "repo", "request_id",
                                             "payload_sha256", "approval")}
    ledger_packet["lookup"] = observation
    return claim(path, fd, journal_id, ledger_packet, positive_receipt=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("init", "claim", "record-positive"))
    parser.add_argument("--journal-dir", required=True)
    parser.add_argument("--journal-id")
    args = parser.parse_args()
    fd = None
    try:
        if (args.command == "init") == (args.journal_id is not None):
            raise ValueError("incorrect journal identity option")
        path, fd = private_directory(args.journal_dir)
        if args.command == "init":
            result, rc = initialize(path, fd)
        else:
            raw = sys.stdin.buffer.read(contract.MAX_INPUT + 1)
            if len(raw) > contract.MAX_INPUT:
                raise ValueError("input exceeds limit")
            packet = json.loads(raw.decode("utf-8"), object_pairs_hook=contract.unique_object)
            result, rc = (record_positive if args.command == "record-positive" else claim)(path, fd, args.journal_id, packet)
    except (OSError, ValueError, UnicodeError, RecursionError, OverflowError, sqlite3.Error):
        # Do not leak paths, SQL content, context or any user-provided text.
        result, rc = blocked("journal_unavailable_or_invalid"), 3
    finally:
        if fd is not None:
            os.close(fd)
    print(json.dumps(result, sort_keys=True))
    return rc


if __name__ == "__main__":
    sys.exit(main())
