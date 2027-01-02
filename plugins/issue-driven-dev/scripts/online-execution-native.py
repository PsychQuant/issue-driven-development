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
import hmac
import hashlib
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


def issue(repo, rid, writer, root, intake_binding=None):
    readback.identity(repo, rid, writer)
    row = readback.read(f"repos/{repo}/issues/{root[2]}")
    readback.lookup.validate_row(row, repo)
    if ("pull_request" in row or row["number"] != root[2]
            or row["id"] != root[3] or row["state"] != "open"):
        raise ValueError("selected issue no longer matches")
    if intake_binding is not None:
        request, digest = intake_binding
        marker = f"<!-- idd:online-intake={request} -->"
        if (not readback.lookup.candidate(row, repo, writer, marker)
                or execution.text_digest(row["title"], row["body"]) != digest):
            raise ValueError("intake payload no longer matches approved request")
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


# This validates the canonical spawn event already observed by the trusted
# coordinator, not a GitHub issue body's assertion or independent approval.
def spawn_eligible(entry, root, child):
    contract.object_fields(entry, ("issue_number", "spawned_by", "spawn_step", "spawn_kind",
                                   "same_file_as_root", "same_skill_as_root", "root_id", "filed_at", "title"))
    if (execution.number(entry["root_id"]) != root[2]
            or execution.number(entry["issue_number"]) != child[2]
            or type(entry["same_file_as_root"]) is not bool or type(entry["same_skill_as_root"]) is not bool
            or not all(isinstance(entry[k], str) and entry[k] for k in ("spawn_step","filed_at","title"))):
        raise ValueError("invalid canonical spawn event")
    if not re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", entry["filed_at"]):
        raise ValueError("invalid spawn filing time")
    datetime.strptime(entry["filed_at"], "%Y-%m-%dT%H:%M:%SZ")
    contract.one_of(entry["spawned_by"], ("idd-implement","idd-verify","idd-plan","idd-diagnose"))
    kind = contract.one_of(entry["spawn_kind"], ("sister-bug","follow-up-finding","tangential",
                                                "sister-concern","upstream-tracking"))
    return kind != "upstream-tracking" and (kind == "sister-bug" or
        entry["same_file_as_root"] or entry["same_skill_as_root"])


def admit_child(transaction, packet, repo, rid, writer, root):
    contract.object_fields(packet, ("schema_version", "root", "run_id", "owner_token", "parent", "child", "spawn"))
    parent, child = execution.root_fields(packet["parent"]), execution.root_fields(packet["child"])
    if (parent[:2] != root[:2] or child[:2] != root[:2]
            or child[2] in (root[2], parent[2]) or child[3] in (root[3], parent[3])):
        raise ValueError("invalid chain identity")
    run_id = contract.digest(packet["run_id"])
    token = execution.token_hash(packet["owner_token"])
    eligible = spawn_eligible(packet["spawn"], root, child)
    # The exact event already observed by the trusted host is pinned prior
    # to external reads. This is not proof that the worker produced it.
    spawn_digest = hashlib.sha256(json.dumps(packet["spawn"],sort_keys=True,
        separators=(",",":"),ensure_ascii=True).encode("ascii")).hexdigest()

    def finish_spawn(db, disposition):
        changed = db.execute("UPDATE native_spawns SET disposition=? WHERE run_id=? AND child_id=? "
            "AND issue=? AND parent_id=? AND spawn_sha256=? AND disposition='pending'",
            (disposition,run_id,child[3],child[2],parent[3],spawn_digest))
        if changed.rowcount != 1:
            raise ValueError("native spawn admission intent changed")


    def parent_depth(db):
        run = db.execute("SELECT repo,issue,scope,token_hash,candidate FROM runs "
                         "WHERE repo_id=? AND issue_id=? AND run_id=?", (rid,root[3],run_id)).fetchone()
        if (run is None or run[:3] != (root[0],root[2],"chain")
                or not hmac.compare_digest(run[3],token) or run[4] is not None):
            raise ValueError("wrong chain owner or frozen candidate")
        row = db.execute("SELECT n.issue,n.depth,n.writer_id,n.ready FROM native_nodes n "
                         "JOIN owners o ON o.run_id=n.run_id AND o.repo_id=? AND o.issue_id=n.issue_id "
                         "AND o.issue=n.issue WHERE n.run_id=? AND n.issue_id=?", (rid,run_id,parent[3])).fetchone()
        if row is None or row[0] != parent[2] or row[2:] != (writer,1):
            raise ValueError("parent was not released by this native coordinator")
        return row[1]

    def refused(db, reason):
        parent_depth(db)
        existing = db.execute("SELECT issue_id FROM refused WHERE run_id=? AND issue=?", (run_id,child[2])).fetchone()
        if existing is not None and existing != (child[3],):
            raise ValueError("refused member identity changed")
        owned = db.execute("SELECT issue,issue_id,run_id FROM owners WHERE repo_id=? AND (issue=? OR issue_id=?)",
                           (rid,child[2],child[3])).fetchall()
        if owned and (len(owned)!=1 or owned[0][:2]!=(child[2],child[3])):
            raise ValueError("child identity conflict")
        if owned and owned[0][2]==run_id:
            return execution.response(reason="child_already_admitted"),3
        db.execute("INSERT OR IGNORE INTO refused VALUES (?,?,?)",(run_id,child[2],child[3]))
        finish_spawn(db,"refused")
        return execution.response("child-blocked",reason,blocked_member=child[2]),3

    def precheck(db):
        depth = parent_depth(db)+1
        refusal = db.execute("SELECT issue_id FROM refused WHERE run_id=? AND issue=?", (run_id,child[2])).fetchone()
        if refusal is not None:
            if refusal != (child[3],):
                raise ValueError("refused member identity changed")
            return depth, execution.response("child-blocked","child_previously_refused",blocked_member=child[2])
        owned = db.execute("SELECT issue,issue_id FROM owners WHERE repo_id=? AND (issue=? OR issue_id=?) "
                           "AND run_id=?", (rid,child[2],child[3],run_id)).fetchall()
        if owned:
            if owned != [(child[2],child[3])]:
                raise ValueError("admitted member identity changed")
            return depth, execution.response("member-held","child_already_admitted_no_restart",member=child[2])
        intent = db.execute("SELECT child_id,issue,parent_id,spawn_sha256,disposition FROM native_spawns "
            "WHERE run_id=? AND (child_id=? OR issue=?)",(run_id,child[3],child[2])).fetchall()
        if intent:
            if len(intent)!=1 or intent[0][:4] != (child[3],child[2],parent[3],spawn_digest):
                raise ValueError("native spawn identity changed")
            # No repeat even when the previous caller died before reservation.
            return depth, execution.response("member-held","native_spawn_already_observed_no_restart",member=child[2])
        db.execute("INSERT INTO native_spawns VALUES (?,?,?,?,?,'pending')",
                   (run_id,child[3],child[2],parent[3],spawn_digest))
        return depth, None

    depth, blocked = transaction(precheck)
    if blocked is not None:
        return blocked, 3
    if not eligible or depth > 3:
        return transaction(lambda db: refused(db,"spawn_ineligible_or_depth_cap"))

    def observe():
        root_created = issue(repo,rid,writer,root)
        parent_created = issue(repo,rid,writer,parent)
        created = issue(repo,rid,writer,child)
        clear(repo,child,created)
        if (issue(repo,rid,writer,child) != created
                or issue(repo,rid,writer,parent) != parent_created
                or issue(repo,rid,writer,root) != root_created):
            raise ValueError("chain identity changed during observation")

    try:
        observe()
    except (OSError, ValueError, TypeError, KeyError, AttributeError, UnicodeError,
            RecursionError, OverflowError, readback.gh_rest.GhError, subprocess.TimeoutExpired):
        # Validated owner, but missing remote evidence: preserve the filed
        # child as not admitted, even if a subsequent retry sees it clear.
        return transaction(lambda db: refused(db,"child_not_conclusively_clear"))

    def reserve(db):
        if parent_depth(db)+1 != depth:
            raise ValueError("parent depth changed")
        result, code = execution.admit(db, {"schema_version":1,"root":packet["root"],
            "run_id":run_id,"owner_token":packet["owner_token"],"child":packet["child"],
            "issue_state":"open","existing_work":"clear"}, native=True)
        if code:
            if result.get("blockers") == ["chain_cap"]:
                return refused(db,"chain_cap")
            if result["status"] == "child-blocked":
                finish_spawn(db,"refused")
            return result,code
        db.execute("INSERT INTO native_nodes VALUES (?,?,?,?,?,?,0)",
                   (run_id,child[3],child[2],parent[3],depth,writer))
        return result,0

    reserved, code = transaction(reserve)
    if code:
        return reserved,code
    # An admitted but withheld child remains in the exact member journal as
    # not-run; do not re-admit it or use it as a parent. The host must include
    # its actual outcome in the separate all-member review manifest.
    try:
        observe()
    except (OSError, ValueError, TypeError, KeyError, AttributeError, UnicodeError,
            RecursionError, OverflowError, readback.gh_rest.GhError, subprocess.TimeoutExpired):
        # Only a positively observed no-dispatch outcome becomes terminal.
        # A crash before this transaction remains pending and blocks freeze.
        transaction(lambda db: finish_spawn(db,"held"))
        return execution.response("member-held","child_post_admission_observation_failed",
                                  member=child[2],depth=depth),3

    def release(db):
        if parent_depth(db)+1 != depth:
            raise ValueError("parent changed")
        row = db.execute("SELECT n.issue,n.parent_id,n.depth,n.writer_id,n.ready FROM native_nodes n "
                         "JOIN owners o ON o.run_id=n.run_id AND o.repo_id=? AND o.issue_id=n.issue_id "
                         "AND o.issue=n.issue WHERE n.run_id=? AND n.issue_id=?", (rid,run_id,child[3])).fetchone()
        if row != (child[2],parent[3],depth,writer,0):
            raise ValueError("child reservation changed")
        db.execute("UPDATE native_nodes SET ready=1 WHERE run_id=? AND issue_id=?", (run_id,child[3]))
        finish_spawn(db,"admitted")
        return execution.response("member-admitted",member=child[2],depth=depth),0
    try:
        return transaction(release)
    except (OSError, ValueError, sqlite3.Error):
        return execution.response("member-held","child_release_unconfirmed",
                                  member=child[2],depth=depth),3


def run(args, packet, *, intake_binding=None):
    is_child = isinstance(packet,dict) and "child" in packet
    if not is_child:
        contract.object_fields(packet, ("schema_version", "root", "source", "scope", "workflow_revision"))
    contract.version(packet["schema_version"])
    root = execution.root_fields(packet["root"])
    repo, rid, writer = contract.repo_name(args.repo), execution.number(args.repo_id), execution.number(args.writer_id)
    ident = contract.digest(args.journal_id)
    if args.authority != "fixed-local" or root[:2] != (repo.lower(), rid):
        raise ValueError("wrong fixed authority")
    if not is_child and packet["source"] == "intake" and intake_binding is None:
        raise ValueError("intake must enter through the canonical scheduling adapter")
    if intake_binding is not None:
        if is_child or packet["source"] != "intake":
            raise ValueError("intake binding only valid for intake root")
        for value in intake_binding:
            contract.digest(value)
    if not is_child:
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
                if (db.execute("PRAGMA user_version").fetchone() != (execution.DB_SCHEMA,)
                        or db.execute("SELECT journal_id FROM metadata WHERE id=1").fetchone() != (ident,)):
                    raise ValueError("wrong fixed authority journal")
                result = operation(db)
                db.execute("COMMIT")
                os.fsync(fd)
                return result
            finally:
                db.close()

        if is_child:
            return admit_child(transaction,packet,repo,rid,writer,root)

        def observe():
            created = issue(repo, rid, writer, root, intake_binding)
            clear(repo, root, created)
            if issue(repo, rid, writer, root, intake_binding) != created:
                raise ValueError("selected issue changed during read")

        def occupied(db):
            return bool(db.execute("SELECT 1 FROM owners WHERE repo_id=? AND (issue_id=? OR issue=?)",
                                   (rid, root[3], root[2])).fetchone())

        if transaction(occupied):
            return execution.response("await-reconciliation", "root_already_reserved"), 3
        observe()
        def reserve(db):
            result, code = execution.reserve(db, dict(
                packet, authority="fixed-local", issue_state="open", existing_work="clear"))
            if not code:
                db.execute("INSERT INTO native_nodes VALUES (?,?,?,NULL,0,?,0)",
                           (result["run_id"],root[3],root[2],writer))
            return result,code
        reserved, code = transaction(reserve)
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
            if row != (root[2], root[3], packet["scope"], packet["workflow_revision"],
                       reserved["run_id"], execution.token_hash(reserved["owner_token"]), reserved["branch"]):
                return False
            node = db.execute("SELECT issue,parent_id,depth,writer_id,ready FROM native_nodes WHERE run_id=? AND issue_id=?",
                              (reserved["run_id"],root[3])).fetchone()
            if node != (root[2],None,0,writer,0):
                return False
            db.execute("UPDATE native_nodes SET ready=1 WHERE run_id=? AND issue_id=?",
                       (reserved["run_id"],root[3]))
            return True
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
