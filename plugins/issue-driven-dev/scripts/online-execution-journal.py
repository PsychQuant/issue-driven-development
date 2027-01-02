#!/usr/bin/env python3
"""Fixed-local root execution and one-shot draft reservation (#988).

Only an approved single-host coordinator may invoke this primitive with
fresh canonical existing-work/identity observations. Board-backed hosts use
Workboard, NOT this journal. It performs no checkout, dispatch, GitHub write,
review, merge or close; reservations are NOT permission to do those things.
Unknown outcome is retained instead of silently starting again.
"""
import argparse
import hashlib
import hmac
import importlib.util
import json
import os
from pathlib import Path
import re
import secrets
import sqlite3
import sys

sys.dont_write_bytecode = True
SPEC = importlib.util.spec_from_file_location("intake_journal", Path(__file__).with_name("online-intake-journal.py"))
journal = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(journal)
contract = journal.contract
DB = "execution.sqlite3"
DB_SCHEMA = 4
ROOT = ("repo", "repo_id", "issue", "issue_id")
SHARED = ("schema_version", "root", "run_id", "scope", "workflow_revision", "members", "member_ids", "blocked_members",
          "branch", "base_ref", "base", "head", "remote_head", "publication")
OBSERVED = ("status", "state", "draft", "same_issue", "head_repo_id", "base_repo_id",
            "member_states", "pr", "pr_id", "observed_writer_id", "observed_text_sha256")


def response(status="blocked", reason=None, **kwargs):
    return {"schema_version": 1, "status": status, "blockers": [reason] if reason else [],
            "execution_reserved": False, "pr_reserved": False, "create_authorized": False,
            "verified": False, "merge": False, "close": False, **kwargs}


def number(value):
    if contract.positive_int(value) > 2**63 - 1:
        raise ValueError("identity exceeds integer range")
    return value


def root_fields(value):
    contract.object_fields(value, ROOT)
    return (contract.repo_name(value["repo"]).lower(), number(value["repo_id"]),
            number(value["issue"]), number(value["issue_id"]))


def sha(value):
    if not isinstance(value, str) or not contract.SHA.fullmatch(value):
        raise ValueError("expected full SHA")
    return value


def ref(value):
    if (not isinstance(value, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_./-]{0,254}", value)
            or ".." in value or "//" in value or value.endswith(("/", "."))
            or any(part.startswith(".") or part.endswith(".lock") for part in value.split("/"))):
        raise ValueError("invalid branch name")
    return value


def token_hash(token):
    return hashlib.sha256(contract.digest(token).encode("ascii")).hexdigest()


def initialize(path, fd):
    f = os.open(DB, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW, 0o600, dir_fd=fd)
    os.close(f)
    identity = secrets.token_hex(32)
    db = journal.connection(path, fd, DB)
    try:
        db.execute("BEGIN IMMEDIATE")
        db.execute("CREATE TABLE metadata (id INTEGER PRIMARY KEY CHECK(id=1), journal_id TEXT NOT NULL)")
        db.execute("INSERT INTO metadata VALUES (1, ?)", (identity,))
        db.execute("""CREATE TABLE runs (
            repo TEXT NOT NULL, repo_id INTEGER NOT NULL, issue INTEGER NOT NULL, issue_id INTEGER NOT NULL,
            scope TEXT NOT NULL CHECK(scope IN ('chain','node')), revision TEXT NOT NULL,
            run_id TEXT NOT NULL UNIQUE, token_hash TEXT NOT NULL, branch TEXT NOT NULL,
            candidate TEXT, pr INTEGER, pr_id INTEGER,
            PRIMARY KEY(repo_id,issue_id), UNIQUE(repo_id,issue),
            CHECK((pr IS NULL AND pr_id IS NULL) OR
                (candidate IS NOT NULL AND pr IS NOT NULL AND pr_id IS NOT NULL)),
            UNIQUE(repo_id,pr), UNIQUE(repo_id,pr_id))""")
        db.execute("""CREATE TABLE owners (
            repo_id INTEGER NOT NULL, issue_id INTEGER NOT NULL, issue INTEGER NOT NULL,
            run_id TEXT NOT NULL, ordinal INTEGER NOT NULL,
            PRIMARY KEY(repo_id,issue_id), UNIQUE(repo_id,issue), UNIQUE(run_id,ordinal))""")
        db.execute("""CREATE TABLE refused (
            run_id TEXT NOT NULL, issue INTEGER NOT NULL, issue_id INTEGER NOT NULL,
            PRIMARY KEY(run_id,issue))""")
        # One authority, no competing lease: native parent relations and
        # post-observation readiness live beside the same ownership index.
        db.execute("""CREATE TABLE native_nodes (
            run_id TEXT NOT NULL, issue_id INTEGER NOT NULL, issue INTEGER NOT NULL,
            parent_id INTEGER, depth INTEGER NOT NULL CHECK(depth BETWEEN 0 AND 3),
            writer_id INTEGER NOT NULL, ready INTEGER NOT NULL CHECK(ready IN (0,1)),
            PRIMARY KEY(run_id,issue_id), UNIQUE(run_id,issue))""")
        # Record an observed native child attempt *before* remote reads. An
        # interrupted attempt is not a completed or absent member. The same
        # transaction serializes admission intent against candidate freeze.
        db.execute("""CREATE TABLE native_spawns (
            run_id TEXT NOT NULL, child_id INTEGER NOT NULL, issue INTEGER NOT NULL,
            parent_id INTEGER NOT NULL, spawn_sha256 TEXT NOT NULL,
            disposition TEXT NOT NULL CHECK(disposition IN ('pending','admitted','refused','held')),
            PRIMARY KEY(run_id,child_id), UNIQUE(run_id,issue))""")
        db.execute(f"PRAGMA user_version={DB_SCHEMA}")
        db.execute("COMMIT")
        os.fsync(fd)
    finally:
        db.close()
    return response("initialized", journal_id=identity), 0


def reserve(db, data):
    contract.object_fields(data, ("schema_version", "authority", "source", "root", "scope",
                                  "workflow_revision", "issue_state", "existing_work"))
    contract.version(data["schema_version"])
    if data["authority"] != "fixed-local":
        return response(reason="use_existing_workboard_authority"), 3
    contract.one_of(data["source"], ("intake", "patrol", "named"))
    root = root_fields(data["root"])
    scope = contract.one_of(data["scope"], contract.SCOPES)
    revision = sha(data["workflow_revision"])
    if data["issue_state"] != "open" or data["existing_work"] != "clear":
        return response(reason="root_not_clear"), 3
    # Same immutable issue wins only once, even if source, scope or revision
    # changes. A changed number or reused numeric slot cannot create a new run.
    row = db.execute("SELECT issue,issue_id FROM owners WHERE repo_id=? AND (issue_id=? OR issue=?)",
                     (root[1], root[3], root[2])).fetchall()
    if row:
        return response("await-reconciliation", "root_already_reserved"), 3
    run_id, token = secrets.token_hex(32), secrets.token_hex(32)
    branch = f"idd/{root[2]}-online-{run_id[:16]}"
    db.execute("INSERT INTO runs VALUES (?,?,?,?,?,?,?,?,?,NULL,NULL,NULL)",
               (*root, scope, revision, run_id, token_hash(token), branch))
    db.execute("INSERT INTO owners VALUES (?,?,?,?,0)", (root[1], root[3], root[2], run_id))
    return response("reserved-once", execution_reserved=True, run_id=run_id, owner_token=token,
                    branch=branch), 0


def text_digest(title, body):
    if (not isinstance(title, str) or not title or not isinstance(body, str)
            or "\0" in title or "\0" in body):
        raise ValueError("invalid publication text")
    return hashlib.sha256(title.encode("utf-8") + b"\0" + body.encode("utf-8")).hexdigest()


def approval_digest(data):
    # Domain-separated canonical digest binds the entire candidate, including
    # the exact writer, title/body hash, base/head SHA and admitted members.
    raw = json.dumps({k: data[k] for k in SHARED}, sort_keys=True,
                     separators=(",", ":"), ensure_ascii=True).encode("ascii")
    return hashlib.sha256(b"idd-draft-candidate-v1\0" + raw).hexdigest()


def candidate(data):
    contract.version(data["schema_version"])
    root = root_fields(data["root"])
    run_id = contract.digest(data["run_id"])
    scope = contract.one_of(data["scope"], contract.SCOPES)
    members = contract.chain_members(scope, data["members"])
    if members[0] != root[2]:
        raise ValueError("root is not first member")
    for n in members:
        number(n)
    member_ids = data["member_ids"]
    contract.object_fields(member_ids, [str(n) for n in members])
    ids = [number(member_ids[str(n)]) for n in members]
    if ids[0] != root[3] or len(set(ids)) != len(ids):
        raise ValueError("invalid member identities")
    blocked = data["blocked_members"]
    if (not isinstance(blocked, list) or any(type(n) is not int or n <= 0 for n in blocked)
            or len(set(blocked)) != len(blocked) or set(members) & set(blocked)
            or (scope == "node" and blocked)):
        raise ValueError("invalid blocked member list")
    for n in blocked:
        number(n)
    publication = data["publication"]
    contract.object_fields(publication, ("writer_id", "text_sha256"))
    number(publication["writer_id"])
    contract.digest(publication["text_sha256"])
    info = {"candidate_sha256": approval_digest(data), "publication": publication, "members": members, "member_ids": member_ids, "blocked_members": blocked, "base_ref": ref(data["base_ref"]), "base": sha(data["base"]),
            "head": sha(data["head"])}
    if sha(data["remote_head"]) != info["head"] or info["base"] == info["head"]:
        raise ValueError("candidate remote head missing or no change")
    return root, run_id, scope, sha(data["workflow_revision"]), ref(data["branch"]), json.dumps(info, sort_keys=True)


def match_run(db, data):
    root, run_id, scope, revision, branch, encoded = candidate(data)
    row = db.execute("SELECT repo,issue,issue_id,scope,revision,run_id,token_hash,branch,candidate,pr,pr_id "
                     "FROM runs WHERE repo_id=? AND issue_id=?", (root[1], root[3])).fetchone()
    if (row is None or row[:6] != (root[0], root[2], root[3], scope, revision, run_id)
            or row[7] != branch):
        return None, encoded
    return row, encoded


def admit(db, data, *, native=False):
    contract.object_fields(data, ("schema_version", "root", "run_id", "owner_token", "child",
                                  "issue_state", "existing_work"))
    contract.version(data["schema_version"])
    root, child = root_fields(data["root"]), root_fields(data["child"])
    run_id = contract.digest(data["run_id"])
    if child[:2] != root[:2] or child[2] == root[2] or child[3] == root[3]:
        return response(reason="invalid_child_identity"), 3
    row = db.execute("SELECT repo,issue,scope,token_hash,candidate FROM runs WHERE repo_id=? AND issue_id=? AND run_id=?",
                     (root[1], root[3], run_id)).fetchone()
    if (row is None or row[:3] != (root[0], root[2], "chain")
            or not hmac.compare_digest(token_hash(data["owner_token"]), row[3]) or row[4] is not None):
        return response(reason="invalid_chain_owner_or_frozen"), 3
    if not native and db.execute("SELECT 1 FROM native_nodes WHERE run_id=?", (run_id,)).fetchone():
        return response(reason="native_chain_requires_native_admission"), 3
    owners = db.execute("SELECT issue,issue_id,run_id FROM owners WHERE repo_id=? AND (issue=? OR issue_id=?)",
                        (child[1], child[2], child[3])).fetchall()
    if owners:
        if len(owners) != 1 or owners[0][:2] != (child[2], child[3]):
            return response(reason="child_identity_conflict"), 3
        if owners[0][2] == run_id:
            return response(reason="child_already_admitted"), 3
        # Persist a refused child separately so the later report cannot
        # silently lose it or count it as an admitted/verified member.
        db.execute("INSERT OR IGNORE INTO refused VALUES (?,?,?)", (run_id, child[2], child[3]))
        return response("child-blocked", "child_owned_by_another_run", blocked_member=child[2]), 3
    if data["issue_state"] != "open" or data["existing_work"] != "clear":
        return response(reason="child_not_clear"), 3
    if db.execute("SELECT 1 FROM refused WHERE run_id=? AND issue=?", (run_id, child[2])).fetchone():
        return response(reason="child_previously_refused"), 3
    count = db.execute("SELECT COUNT(*) FROM owners WHERE run_id=?", (run_id,)).fetchone()[0]
    if not 1 <= count < contract.CHAIN_LIMIT:
        return response(reason="chain_cap"), 3
    db.execute("INSERT INTO owners VALUES (?,?,?,?,?)", (child[1], child[3], child[2], run_id, count))
    return response("member-admitted", member=child[2]), 0


def prepare(db, data):
    contract.object_fields(data, SHARED + ("owner_token", "approval", "title", "body"))
    row, encoded = match_run(db, data)
    if row is None or not hmac.compare_digest(token_hash(data["owner_token"]), row[6]):
        return response(reason="wrong_run_owner"), 3
    if row[8] is not None:
        return response("await-reconciliation", "publication_already_reserved"), 3
    approval = data["approval"]
    contract.object_fields(approval, ("status", "candidate_sha256"))
    if (approval["status"] != "approved"
            or contract.digest(approval["candidate_sha256"]) != approval_digest(data)
            or text_digest(data["title"], data["body"]) != data["publication"]["text_sha256"]):
        return response(reason="publication_approval_or_text_mismatch"), 3
    root = root_fields(data["root"])
    native_root = db.execute("SELECT writer_id,ready FROM native_nodes WHERE run_id=? AND issue_id=?",
                             (row[5],root[3])).fetchone()
    if native_root is not None and native_root != (data["publication"]["writer_id"],1):
        return response(reason="native_root_writer_or_readiness_mismatch"), 3
    owned = db.execute("SELECT issue,issue_id FROM owners WHERE run_id=? ORDER BY ordinal", (row[5],)).fetchall()
    if native_root is not None:
        spawns = db.execute("SELECT issue,child_id,disposition FROM native_spawns WHERE run_id=?", (row[5],)).fetchall()
        if any(state == "pending" for _,_,state in spawns):
            return response(reason="native_spawn_admission_unresolved"), 3
        # A terminal record is only valid when reflected by the actual same
        # authority's ownership/refusal rows. Do not freeze a missing record.
        nodes = db.execute("SELECT issue,issue_id,ready FROM native_nodes WHERE run_id=? AND issue_id<>?",
                           (row[5],root[3])).fetchall()
        terminal = {(n,i,"admitted" if ready else "held") for n,i,ready in nodes}
        terminal.update((n,i,"refused") for n,i in db.execute(
            "SELECT issue,issue_id FROM refused WHERE run_id=?",(row[5],)))
        if (set(spawns) != terminal or {(n,i) for n,i,_ in nodes} != set(owned[1:])):
            return response(reason="native_spawn_disposition_mismatch"), 3
    admitted = [t[0] for t in owned]
    admitted_ids = {str(n): i for n, i in owned}
    refused = [t[0] for t in db.execute("SELECT issue FROM refused WHERE run_id=? ORDER BY issue", (row[5],))]
    if (data["members"] != admitted or data["member_ids"] != admitted_ids
            or data["blocked_members"] != refused):
        return response(reason="candidate_members_mismatch"), 3
    db.execute("UPDATE runs SET candidate=? WHERE run_id=?", (encoded, row[5]))
    return response("draft-reserved-once", pr_reserved=True, run_id=row[5], branch=row[7]), 0


def reconcile(db, data):
    contract.object_fields(data, SHARED + OBSERVED)
    if (data["status"] != "unique" or data["state"] != "open" or data["draft"] is not True
            or data["same_issue"] is not True):
        return response(reason="draft_readback_not_unique_open"), 3
    row, encoded = match_run(db, data)
    root = root_fields(data["root"])
    if row is None or row[8] != encoded:
        return response(reason="candidate_mismatch_or_not_prepared"), 3
    if (number(data["observed_writer_id"]) != data["publication"]["writer_id"]
            or contract.digest(data["observed_text_sha256"]) != data["publication"]["text_sha256"]):
        return response(reason="publication_receipt_mismatch"), 3
    if number(data["head_repo_id"]) != root[1] or number(data["base_repo_id"]) != root[1]:
        return response(reason="wrong_draft_repository"), 3
    contract.object_fields(data["member_states"], [str(n) for n in data["members"]])
    if any(value != "open" for value in data["member_states"].values()):
        return response(reason="member_not_open"), 3
    pr, pr_id = number(data["pr"]), number(data["pr_id"])
    if row[9:] != (None, None) and row[9:] != (pr, pr_id):
        return response(reason="draft_identity_changed"), 3
    db.execute("UPDATE runs SET pr=?,pr_id=? WHERE run_id=?", (pr, pr_id, row[5]))
    # Routing only: the caller must read the actual evidence and use the
    # canonical online handoff to choose test or review; never mark verified.
    return response("resume-existing-draft", run_id=row[5], branch=row[7], pr=pr,
                    pr_id=pr_id, head=data["head"], blocked_members=data["blocked_members"]), 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("init", "reserve", "admit", "prepare", "reconcile"))
    parser.add_argument("--journal-dir", required=True)
    parser.add_argument("--journal-id")
    args = parser.parse_args()
    fd = None
    try:
        if (args.command == "init") == (args.journal_id is not None):
            raise ValueError("incorrect journal identity option")
        path, fd = journal.private_directory(args.journal_dir)
        if args.command == "init":
            result, code = initialize(path, fd)
        else:
            ident = contract.digest(args.journal_id)
            raw = sys.stdin.buffer.read(contract.MAX_INPUT + 1)
            if len(raw) > contract.MAX_INPUT:
                raise ValueError("input too large")
            data = json.loads(raw.decode("utf-8"), object_pairs_hook=contract.unique_object)
            db = journal.connection(path, fd, DB)
            try:
                db.execute("BEGIN IMMEDIATE")
                if (db.execute("PRAGMA user_version").fetchone() != (DB_SCHEMA,)
                        or db.execute("SELECT journal_id FROM metadata WHERE id=1").fetchone() != (ident,)):
                    raise ValueError("wrong fixed authority journal")
                result, code = {"reserve": reserve, "admit": admit, "prepare": prepare, "reconcile": reconcile}[args.command](db, data)
                if code == 0 or result["status"] == "child-blocked":
                    db.execute("COMMIT")
                    os.fsync(fd)
            finally:
                db.close()
    except (OSError, ValueError, TypeError, KeyError, UnicodeError, OverflowError, RecursionError, sqlite3.Error):
        result, code = response(reason="execution_journal_unavailable_or_invalid"), 3
    finally:
        if fd is not None:
            os.close(fd)
    print(json.dumps(result, sort_keys=True))
    return code


if __name__ == "__main__":
    sys.exit(main())
