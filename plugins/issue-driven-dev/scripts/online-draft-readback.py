#!/usr/bin/env python3
"""Read an actual GitHub.com draft and reconcile a fixed-local frozen run.

Only the trusted fixed host invokes this readback adapter; the writer, repo
and journal pins are private host configuration. No checkout, dispatch,
POST, retry, publication permission, takeover, verification or merge.
Workboard-backed hosts must use their existing authority, not this ledger.
"""
import argparse
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
from urllib.parse import urlencode

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
# share modules loaded by the actual canonical read transport and journal
from importlib import import_module

execution = import_module("online-execution-journal")
lookup = import_module("online-intake-lookup")
native = import_module("online-intake-native")
from issuerefs import numbers, COMMIT_REFS, DECL, _outside_fences

contract = execution.contract
gh_rest = lookup.gh_rest


def read(path):
    rc, stdout = native.fixed_call([gh_rest.gh_bin(), "api", path, "--hostname", lookup.HOST], timeout=30)
    if rc:
        raise ValueError("remote read unavailable")
    return json.loads(stdout.decode("utf-8"), object_pairs_hook=contract.unique_object)


def repo_identity(row, repo, rid):
    return (isinstance(row, dict) and type(row.get("id")) is int
            and row["id"] == rid and isinstance(row.get("full_name"), str)
            and row["full_name"].lower() == repo.lower())


def identity(repo, rid, writer):
    user, remote = read("user"), read(f"repos/{repo}")
    if (not isinstance(user, dict) or type(user.get("id")) is not int
            or user["id"] != writer or not repo_identity(remote, repo, rid)
            or str(remote.get("html_url")).lower() != f"https://github.com/{repo}".lower()):
        raise ValueError("fixed writer or repository changed")


def pr_fields(row, repo, rid, writer, data):
    n, pid = execution.number(row["number"]), execution.number(row["id"])
    if (row["state"] != "open" or row["draft"] is not True
            or str(row["html_url"]).lower() != f"https://github.com/{repo}/pull/{n}".lower()
            or type(row["user"]["id"]) is not int or row["user"]["id"] != writer):
        raise ValueError("not the expected open draft")
    for label, ref, sha in (("head", data["branch"], data["head"]),
                            ("base", data["base_ref"], data["base"])):
        side = row[label]
        if (side["ref"] != ref or side["sha"] != sha
                or not repo_identity(side["repo"], repo, rid)):
            raise ValueError("draft location or commit changed")
    title, body = row["title"], row["body"]
    if execution.text_digest(title, body) != data["publication"]["text_sha256"]:
        raise ValueError("draft text differs from reserved publication")
    declarations(body, data)
    return (n, pid, title, body)


def declarations(body, data):
    # Use the shared PR matching definition, not a second regex. Require
    # declared Refs for every admitted member; additional declarations stop.
    if (set(numbers(body)[0]) != set(data["members"])
            or set(numbers(body, COMMIT_REFS)[0]) != set(data["members"])
            or any(DECL.match(line) and not COMMIT_REFS.match(line) and numbers(line)[0]
                   for line in _outside_fences(body))):
        raise ValueError("draft declarations do not match admitted members")


def member_states(repo, data):
    observed = {}
    for n in data["members"]:
        row = read(f"repos/{repo}/issues/{n}")
        lookup.validate_row(row, repo)
        if ("pull_request" in row or row["number"] != n or row["id"] != data["member_ids"][str(n)]
                or row["state"] != "open"):
            raise ValueError("admitted member changed")
        observed[str(n)] = row["state"]
    return observed


def refs(repo, data):
    for name, sha in ((data["branch"], data["head"]), (data["base_ref"], data["base"])):
        ref = "refs/heads/" + name
        row = read(f"repos/{repo}/git/ref/heads/{name}")
        if row["ref"] != ref or row["object"]["type"] != "commit" or row["object"]["sha"] != sha:
            raise ValueError("remote branch changed")


def draft_rows(repo, data):
    rows = []
    owner = repo.split("/")[0]
    for page in range(1, lookup.PAGE_LIMIT + 1):
        q = urlencode({"state":"all", "head":owner+":"+data["branch"], "sort":"created",
                       "direction":"asc", "per_page":lookup.PAGE_SIZE, "page":page})
        batch = read(f"repos/{repo}/pulls?{q}")
        if not isinstance(batch, list) or len(batch) > lookup.PAGE_SIZE:
            raise ValueError("invalid draft list")
        rows.extend(batch)
        if len(rows) > 1:
            raise ValueError("ambiguous draft, including historical PR")
        if len(batch) < lookup.PAGE_SIZE:
            break
    else:
        raise ValueError("incomplete draft list")
    return rows


def observe(repo, rid, writer, data):
    identity(repo, rid, writer)
    refs(repo, data)
    member_states(repo, data)
    rows = draft_rows(repo, data)
    if len(rows) != 1:
        raise ValueError("draft not observed")
    selected = pr_fields(rows[0], repo, rid, writer, data)
    latest = read(f"repos/{repo}/pulls/{selected[0]}")
    if pr_fields(latest, repo, rid, writer, data) != selected:
        raise ValueError("draft changed during readback")
    states = member_states(repo, data)
    refs(repo, data)
    identity(repo, rid, writer)
    # Observations are synthesized only here, never accepted from the caller.
    return dict(data, status="unique", state="open", draft=True, same_issue=True,
                head_repo_id=rid, base_repo_id=rid, member_states=states,
                pr=selected[0], pr_id=selected[1], observed_writer_id=writer,
                observed_text_sha256=execution.text_digest(selected[2], selected[3]))


def run(args, data):
    contract.object_fields(data, execution.SHARED)
    root, *_ = execution.candidate(data)
    repo, rid = contract.repo_name(args.repo), execution.number(args.repo_id)
    writer = execution.number(args.writer_id)
    if (args.authority != "fixed-local" or root[:2] != (repo.lower(), rid)
            or writer != data["publication"]["writer_id"]):
        raise ValueError("wrong fixed authority")
    ident = contract.digest(args.journal_id)
    path, fd = execution.journal.private_directory(args.journal_dir)
    try:
        def pinned(db):
            if (db.execute("PRAGMA user_version").fetchone() != (execution.DB_SCHEMA,)
                    or db.execute("SELECT journal_id FROM metadata WHERE id=1").fetchone() != (ident,)):
                raise ValueError("wrong fixed authority journal")
            row, encoded = execution.match_run(db, data)
            if row is None or row[8] != encoded:
                raise ValueError("no matching frozen publication")

        def assert_directory():
            path_stat, fd_stat = path.stat(), os.fstat(fd)
            if (path_stat.st_dev, path_stat.st_ino) != (fd_stat.st_dev, fd_stat.st_ino):
                raise ValueError("fixed authority directory changed")

        # Do not hold a database connection/lock across network. The final
        # transaction reopens the pinned journal and checks the candidate again.
        assert_directory()
        db = execution.journal.connection(path, fd, execution.DB)
        try:
            db.execute("BEGIN")
            pinned(db)
            db.execute("COMMIT")
        finally:
            db.close()
        observed = observe(repo, rid, writer, data)
        assert_directory()
        db = execution.journal.connection(path, fd, execution.DB)
        try:
            db.execute("BEGIN IMMEDIATE")
            pinned(db)
            result, code = execution.reconcile(db, observed)
            if code == 0:
                db.execute("COMMIT")
                os.fsync(fd)
            return result, code
        finally:
            db.close()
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
    args = parser.parse_args()
    try:
        raw = sys.stdin.buffer.read(contract.MAX_INPUT + 1)
        if len(raw) > contract.MAX_INPUT:
            raise ValueError("input too large")
        data = json.loads(raw.decode("utf-8"), object_pairs_hook=contract.unique_object)
        result, code = run(args, data)
    except (OSError, ValueError, TypeError, KeyError, AttributeError, UnicodeError,
            RecursionError, OverflowError, sqlite3.Error, gh_rest.GhError, subprocess.TimeoutExpired):
        result, code = execution.response(reason="native_draft_readback_unavailable_or_conflicting"), 3
    print(json.dumps(result, sort_keys=True))
    return code


if __name__ == "__main__":
    sys.exit(main())
