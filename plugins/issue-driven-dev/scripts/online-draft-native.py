#!/usr/bin/env python3
"""Fixed-local one-shot draft publication using the existing canonical egress.

Invoke only inside the trusted single-host coordinator after actual approval
and canonical publication preflight. The approval object is an observation,
not a signature or authority; this is not a public endpoint or Workboard
lease. No checkout, owner takeover, ready PR, model request, merge or close.
"""
import argparse
import hashlib
import hmac
from importlib import import_module
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))
readback = import_module("online-draft-readback")
execution = readback.execution
contract = execution.contract
native = readback.native


def exact_receipt(receipt, repo, rid, writer, data):
    contract.object_fields(receipt, ("schema_version", "status", "repo", "repo_id",
        "writer_id", "pr", "pr_id", "state", "draft", "base_ref", "base",
        "branch", "head", "text_sha256", "url"))
    contract.version(receipt["schema_version"])
    pr, pid = execution.number(receipt["pr"]), execution.number(receipt["pr_id"])
    if (receipt["status"] != "created" or receipt["state"] != "open"
            or receipt["draft"] is not True or contract.repo_name(receipt["repo"]).lower() != repo.lower()
            or execution.number(receipt["repo_id"]) != rid or execution.number(receipt["writer_id"]) != writer
            or receipt["url"].lower() != f"https://github.com/{repo}/pull/{pr}".lower()
            or any(receipt[key] != data[key] for key in ("base_ref", "base", "branch", "head"))
            or receipt["text_sha256"] != data["publication"]["text_sha256"]):
        raise ValueError("positive draft receipt mismatch")
    return pr, pid


def run(args, packet):
    contract.object_fields(packet, execution.SHARED + ("owner_token", "approval", "title", "body"))
    data = {key: packet[key] for key in execution.SHARED}
    root, *_ = execution.candidate(data)
    repo, rid = contract.repo_name(args.repo), execution.number(args.repo_id)
    writer = execution.number(args.writer_id)
    ident = contract.digest(args.journal_id)
    approval = packet["approval"]
    contract.object_fields(approval, ("status", "candidate_sha256"))
    if (args.authority != "fixed-local" or root[:2] != (repo.lower(), rid)
            or writer != data["publication"]["writer_id"]
            or approval["status"] != "approved"
            or contract.digest(approval["candidate_sha256"]) != execution.approval_digest(data)
            or execution.text_digest(packet["title"], packet["body"]) != data["publication"]["text_sha256"]):
        raise ValueError("wrong publication authority or approval observation")
    readback.declarations(packet["body"], data)
    token = execution.token_hash(packet["owner_token"])
    if args.shown is not None:
        contract.digest(args.shown)
    path, fd = execution.journal.private_directory(args.journal_dir)
    try:
        def transaction(operation):
            # Never keep the lock across network operations. On every write
            # reopen the original private directory and check its journal ID.
            ps, fs = path.stat(), os.fstat(fd)
            if (ps.st_dev, ps.st_ino) != (fs.st_dev, fs.st_ino):
                raise ValueError("fixed authority directory changed")
            db = execution.journal.connection(path, fd, execution.DB)
            try:
                db.execute("BEGIN IMMEDIATE")
                if (db.execute("PRAGMA user_version").fetchone() != (execution.DB_SCHEMA,)
                        or db.execute("SELECT journal_id FROM metadata WHERE id=1").fetchone() != (ident,)):
                    raise ValueError("wrong fixed authority journal")
                row, encoded = execution.match_run(db, data)
                if row is None or not hmac.compare_digest(token, row[6]):
                    raise ValueError("wrong run owner")
                if row[8] is not None and row[8] != encoded:
                    raise ValueError("frozen publication changed")
                result = operation(db, row, encoded)
                db.execute("COMMIT")
                os.fsync(fd)
                return result
            finally:
                db.close()

        def reconcile():
            # Only fresh all-state/individual remote observation can return
            # resume-existing-draft, even after a positive POST receipt.
            return readback.run(args, data)

        def clear_branch():
            readback.identity(repo, rid, writer)
            readback.refs(repo, data)
            readback.member_states(repo, data)
            if readback.draft_rows(repo, data):
                raise ValueError("branch already has a PR, including historical PRs")

        frozen = transaction(lambda db, row, encoded: row[8] is not None)
        if frozen:
            return reconcile()
        clear_branch()
        reserved, code = transaction(lambda db, row, encoded: execution.prepare(db, packet))
        if code:
            if reserved["status"] == "await-reconciliation":
                return reconcile()
            return reserved, code
        if reserved["status"] != "draft-reserved-once" or reserved["pr_reserved"] is not True:
            raise ValueError("no winning durable draft reservation")
        # A failed preflight after the irreversible reservation is also held;
        # it is never another opportunity to reserve, even if no POST occurred.
        clear_branch()
        title, body = packet["title"], packet["body"]
        location = hashlib.sha256("\0".join((repo.lower(), data["base_ref"], data["branch"])).encode("utf-8")).hexdigest()
        pin = f"{rid}:{writer}:{data['base']}:{data['head']}:{data['publication']['text_sha256']}:{location}"
        try:
            with tempfile.TemporaryDirectory(prefix="idd-draft-egress-") as directory:
                body_file = Path(directory) / "body"
                body_file.write_bytes(body.encode("utf-8"))
                body_file.chmod(0o600)
                command = ["bash", str(ROOT / "gh-egress.sh"), "pr-create", "--repo", repo,
                           "--title=" + title, "--body-file", str(body_file), "--base", data["base_ref"],
                           "--head", data["branch"], "--draft", "--draft-receipt=" + pin,
                           "--scrub-attested", args.scrub_attested]
                if args.shown is not None:
                    command += ["--shown", args.shown]
                rc, stdout = native.fixed_call(command)
        except (OSError, subprocess.TimeoutExpired):
            return reconcile()
        if rc == 0:
            receipt = json.loads(stdout.decode("utf-8"), object_pairs_hook=contract.unique_object)
            pr, pid = exact_receipt(receipt, repo, rid, writer, data)

            def pin_positive(db, row, encoded):
                if row[8] != encoded or row[9:] not in ((None, None), (pr, pid)):
                    raise ValueError("positive draft receipt conflicts with durable identity")
                # Pin the exact creation identity before a mutable/list read.
                # This is NOT a reconciled or independently verified PR.
                db.execute("UPDATE runs SET pr=?,pr_id=? WHERE run_id=?", (pr, pid, row[5]))
            transaction(pin_positive)
        # No automatic replay for non-zero exit, lost response or refusal.
        return reconcile()
    finally:
        os.close(fd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--authority", required=True)
    parser.add_argument("--repo", required=True)
    parser.add_argument("--repo-id", required=True, type=int)
    parser.add_argument("--writer-id", required=True, type=int)
    parser.add_argument("--journal-dir", required=True)
    parser.add_argument("--journal-id", required=True)
    parser.add_argument("--scrub-attested", choices=("enforce", "warn", "light"), required=True)
    parser.add_argument("--shown")
    args = parser.parse_args()
    try:
        raw = sys.stdin.buffer.read(contract.MAX_INPUT + 1)
        if len(raw) > contract.MAX_INPUT:
            raise ValueError("input too large")
        data = json.loads(raw.decode("utf-8"), object_pairs_hook=contract.unique_object)
        result, code = run(args, data)
    except (OSError, ValueError, TypeError, KeyError, AttributeError, UnicodeError,
            RecursionError, OverflowError, sqlite3.Error, readback.gh_rest.GhError, subprocess.TimeoutExpired):
        result, code = execution.response(reason="native_draft_publication_unavailable_or_conflicting"), 3
    print(json.dumps(result, sort_keys=True))
    return code


if __name__ == "__main__":
    sys.exit(main())
