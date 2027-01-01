#!/usr/bin/env python3
"""Fixed-local pre-checkout admission through the existing execution journal.

Only a trusted, approved single-host coordinator invokes this adapter. Source
selectors never supply an open/clear observation. No checkout, execution,
model call, GitHub write, lease transfer, merge or close occurs here.
"""
import argparse
from datetime import datetime
from importlib import import_module
import json
import os
from pathlib import Path
import re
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


def git_environment():
    # Git must never discover the invoking process's repository or use its
    # index/object directories. The fixed host owns the Git credential setup
    # (including any trusted transport mapping); no request controls it.
    forbidden = {"GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE",
                 "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES",
                 "GIT_NAMESPACE", "GIT_QUARANTINE_PATH", "GIT_PREFIX",
                 "GIT_CONFIG", "GIT_CONFIG_COUNT", "GIT_CONFIG_PARAMETERS"}
    env = {k: v for k, v in os.environ.items() if k not in forbidden
           and not k.startswith(("GIT_CONFIG_KEY_", "GIT_CONFIG_VALUE_"))}
    env.update(GIT_TERMINAL_PROMPT="0", GIT_OPTIONAL_LOCKS="0")
    return env


def command(argv, env):
    code, out = native.fixed_call(argv, env=env)
    if code:
        raise ValueError("canonical read unavailable")
    return out


def issue(repo, rid, writer, root):
    readback.identity(repo, rid, writer)
    row = readback.read(f"repos/{repo}/issues/{root[2]}")
    readback.lookup.validate_row(row, repo)
    if ("pull_request" in row or row["number"] != root[2]
            or row["id"] != root[3] or row["state"] != "open"):
        raise ValueError("selected issue no longer matches")
    created = row["created_at"]
    if not isinstance(created, str) or not re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", created):
        raise ValueError("issue creation time unavailable")
    datetime.strptime(created, "%Y-%m-%dT%H:%M:%SZ")
    return created


def clear(repo, root, created):
    # A new bare observation repository, not a workflow checkout or the
    # user's main. Fetch all branches, never use --skip-branches.
    env = git_environment()
    env.update(GH_HOST="github.com", IDD_EXISTING_WORK_REPO_ID=str(root[1]))
    with tempfile.TemporaryDirectory(prefix="idd-native-observe-") as tmp:
        directory = Path(tmp) / "check.git"
        url = f"https://github.com/{repo}.git"
        command(["git", "init", "--quiet", "--bare", "--template=", str(directory)], env)
        git = ["git", "-C", str(directory), "config", "--local"]
        command(git + ["remote.origin.url", url], env)
        fetchspec = "+refs/heads/*:refs/remotes/origin/*"
        command(git + ["remote.origin.fetch", fetchspec], env)
        # Global configuration can otherwise inject a negative refspec that
        # silently omits an already-claimed branch even when fetch succeeds.
        effective = ["git", "-C", str(directory), "config", "--get-all"]
        if (command(effective + ["remote.origin.fetch"], env) != (fetchspec + "\n").encode()
                or command(effective + ["remote.origin.url"], env) != (url + "\n").encode()):
            raise ValueError("fixed Git observation does not fetch exactly all remote branches")
        compare = command([sys.executable, "-I", str(ROOT / "origin-repo.py"),
                           "--cwd", str(directory), "--repo", f"github.com/{repo}"], env)
        if compare != b"same\n":
            raise ValueError("canonical Git origin does not name the selected repository")
        # The same freshly observed issue metadata feeds the canonical check;
        # other PR/branch matching rules remain in that existing helper.
        items = Path(tmp) / "issues.json"
        items.write_text(json.dumps([{"number":root[2], "state":"OPEN", "createdAt":created}]), encoding="utf-8")
        raw = command(["bash", str(ROOT / "check-existing-work.sh"), "--cwd", str(directory),
                       "--issues-file", str(items), repo, str(root[2])], env)
        out = json.loads(raw.decode("utf-8"), object_pairs_hook=contract.unique_object)
        if (not isinstance(out, dict) or out.get("repo") != repo or out.get("errors") != []
                or type(out.get("truncated")) is not bool or set(out["issues"]) != {str(root[2])}
                or out["issues"][str(root[2])]["verdict"] != "clear"
                or not isinstance(out["issues"][str(root[2])].get("evidence"), list)):
            raise ValueError("existing work not conclusively clear")
        # A bare repo cannot see unpublished work elsewhere; all fixed-host
        # selectors must use the same durable authority. Other workboard/
        # cross-repository hosts are not supported by this adapter.


def run(args, packet):
    contract.object_fields(packet, ("schema_version", "root", "source", "scope", "workflow_revision"))
    contract.version(packet["schema_version"])
    root = execution.root_fields(packet["root"])
    repo, rid, writer = contract.repo_name(args.repo), execution.number(args.repo_id), execution.number(args.writer_id)
    ident = contract.digest(args.journal_id)
    if args.authority != "fixed-local" or root[:2] != (repo.lower(), rid):
        raise ValueError("wrong fixed authority")
    contract.one_of(packet["source"], ("intake", "patrol", "named"))
    contract.one_of(packet["scope"], contract.SCOPES)
    execution.sha(packet["workflow_revision"])
    path, fd = execution.journal.private_directory(args.journal_dir)
    try:
        def transaction(operation):
            ps, fs = path.stat(), os.fstat(fd)
            if (ps.st_dev, ps.st_ino) != (fs.st_dev, fs.st_ino):
                raise ValueError("fixed authority directory changed")
            db = execution.journal.connection(path, fd, execution.DB)
            try:
                db.execute("BEGIN IMMEDIATE")
                if (db.execute("PRAGMA user_version").fetchone() != (2,)
                        or db.execute("SELECT journal_id FROM metadata WHERE id=1").fetchone() != (ident,)):
                    raise ValueError("wrong fixed authority journal")
                result = operation(db)
                db.execute("COMMIT")
                os.fsync(fd)
                return result
            finally:
                db.close()

        def observe():
            created = issue(repo, rid, writer, root)
            clear(repo, root, created)
            if issue(repo, rid, writer, root) != created:
                raise ValueError("selected issue changed during read")

        def occupied(db):
            return bool(db.execute("SELECT 1 FROM owners WHERE repo_id=? AND (issue_id=? OR issue=?)",
                                   (rid, root[3], root[2])).fetchone())

        if transaction(occupied):
            return execution.response("await-reconciliation", "root_already_reserved"), 3
        observe()
        reserved, code = transaction(lambda db: execution.reserve(db, dict(
            packet, authority="fixed-local", issue_state="open", existing_work="clear")))
        if code:
            return reserved, code
        if reserved["status"] != "reserved-once" or reserved["execution_reserved"] is not True:
            raise ValueError("no winning durable reservation")
        # Reobserve after irreversible reservation. A changed/unknown PR,
        # branch or issue state withholds the owner token permanently. This
        # is not a GitHub atomic snapshot; no external worker CAS is implied.
        observe()

        def still_owner(db):
            row = db.execute("SELECT issue,issue_id,scope,revision,run_id,token_hash,branch FROM runs "
                             "WHERE repo_id=? AND issue_id=?", (rid, root[3])).fetchone()
            return row == (root[2], root[3], packet["scope"], packet["workflow_revision"],
                           reserved["run_id"], execution.token_hash(reserved["owner_token"]), reserved["branch"])
        if not transaction(still_owner):
            raise ValueError("fixed execution reservation changed before return")
        return reserved, 0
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
        packet = json.loads(raw.decode("utf-8"), object_pairs_hook=contract.unique_object)
        result, code = run(args, packet)
    except (OSError, ValueError, TypeError, KeyError, AttributeError, UnicodeError,
            RecursionError, OverflowError, sqlite3.Error, readback.gh_rest.GhError, subprocess.TimeoutExpired):
        result, code = execution.response(reason="native_execution_admission_unavailable_or_conflicting"), 3
    print(json.dumps(result, sort_keys=True))
    return code


if __name__ == "__main__":
    sys.exit(main())
