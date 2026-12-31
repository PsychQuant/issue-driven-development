"""Fixed-local continuation and patrol must share one execution authority."""
from concurrent.futures import ThreadPoolExecutor
import json
import hashlib
import os
from pathlib import Path
import subprocess
import sqlite3
import sys
import tempfile
import threading
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "online-execution-journal.py"
ROOT = {"repo": "owner/repo", "repo_id": 55, "issue": 42, "issue_id": 1042}
REV = "a" * 40
BASE = "b" * 40
HEAD = "c" * 40
CHILD = dict(ROOT, issue=43, issue_id=1043)


class Execution(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.directory = self.root / "private"
        self.directory.mkdir(mode=0o700)
        code, result = self.call("init")
        self.assertEqual(code, 0, result)
        self.journal_id = result["journal_id"]

    def call(self, command, data=None, *, journal_id=None):
        argv = [sys.executable, "-I", str(SCRIPT), command, "--journal-dir", str(self.directory)]
        if command != "init":
            argv += ["--journal-id", journal_id or self.journal_id]
        p = subprocess.run(argv, input="" if data is None else json.dumps(data), text=True,
                           capture_output=True, timeout=20)
        self.assertTrue(p.stdout, p.stderr)
        result = json.loads(p.stdout)
        self.assertFalse(result["create_authorized"])
        self.assertFalse(result["verified"])
        self.assertFalse(result["merge"])
        self.assertFalse(result["close"])
        return p.returncode, result

    def reserve(self, *, source="intake", scope="chain", root=None, work="clear", state="open",
                authority="fixed-local"):
        return self.call("reserve", {"schema_version": 1, "authority": authority, "source": source,
                                    "root": root or ROOT, "scope": scope, "workflow_revision": REV,
                                    "issue_state": state, "existing_work": work})

    def candidate(self, owner, **changes):
        data = {"schema_version": 1, "root": ROOT, "run_id": owner["run_id"],
                "owner_token": owner["owner_token"], "scope": "chain",
                "workflow_revision": REV, "members": [42, 43], "blocked_members": [], "branch": owner["branch"],
                "base": BASE, "base_ref": "main", "head": HEAD, "remote_head": HEAD}
        data.update(changes)
        if "member_ids" not in changes:
            data["member_ids"] = {str(n):1000+n for n in data["members"]}
        body = "Refs " + " ".join("#"+str(n) for n in data["members"])
        title = "Draft fixture"
        data["publication"] = {"writer_id":19, "text_sha256":
            hashlib.sha256(title.encode()+b"\0"+body.encode()).hexdigest()}
        shared = {k:v for k,v in data.items() if k != "owner_token"}
        digest = hashlib.sha256(b"idd-draft-candidate-v1\0"+json.dumps(
            shared,sort_keys=True,separators=(",",":"),ensure_ascii=True).encode("ascii")).hexdigest()
        data.update(title=title,body=body,approval={"status":"approved","candidate_sha256":digest})
        return data

    def admit(self, owner, child=CHILD):
        return self.call("admit", {"schema_version": 1, "root": ROOT, "run_id": owner["run_id"],
                                   "owner_token": owner["owner_token"], "child": child,
                                   "issue_state": "open", "existing_work": "clear"})

    def observed(self, owner, **changes):
        data = {k: v for k, v in self.candidate(owner).items() if k not in ("owner_token","title","body","approval")}
        data.update({"status": "unique", "state": "open", "draft": True, "same_issue": True,
                     "head_repo_id": 55, "base_repo_id": 55, "member_states": {"42": "open", "43": "open"},
                     "remote_head": HEAD, "pr": 88, "pr_id": 1088})
        data.update(changes)
        if "member_ids" not in changes:
            data["member_ids"] = {str(n):1000+n for n in data["members"]}
        if "publication" not in changes and "members" in changes:
            data["publication"]=self.candidate(owner, members=changes["members"])["publication"]
        data.setdefault("observed_writer_id",data["publication"]["writer_id"])
        data.setdefault("observed_text_sha256",data["publication"]["text_sha256"])
        return data

    def test_intake_and_patrol_barrier_one_start_one_candidate_one_draft(self):
        barrier = threading.Barrier(2)
        started = self.root / "started"
        draft = self.root / "draft"
        def worker(source):
            barrier.wait(timeout=5)
            code, out = self.reserve(source=source)
            if out["execution_reserved"]:
                with started.open("x") as f:
                    f.write(out["branch"])
                self.assertEqual(self.admit(out)[0], 0)
                pcode, prepared = self.call("prepare", self.candidate(out))
                self.assertEqual(pcode, 0, prepared)
                self.assertTrue(prepared["pr_reserved"])
                with draft.open("x") as f:
                    json.dump(self.observed(out), f)
            return code, out
        with ThreadPoolExecutor(2) as pool:
            results = list(pool.map(worker, ["intake", "patrol"]))
        self.assertCountEqual([c for c, _ in results], [0, 3])
        winner = next(o for _, o in results if o["execution_reserved"])
        self.assertEqual(sum(o["execution_reserved"] for _, o in results), 1)
        self.assertEqual(started.read_text(), winner["branch"])
        # Simulate crash after the fake server created the draft but before
        # reporting. All calls are fresh processes, not in-memory locks.
        self.assertFalse(self.reserve(source="patrol")[1]["execution_reserved"])
        self.assertFalse(self.call("prepare", self.candidate(winner))[1]["pr_reserved"])
        for _ in range(2):
            code, out = self.call("reconcile", json.loads(draft.read_text()))
            self.assertEqual((code, out["status"], out["pr"], out["head"]),
                             (0, "resume-existing-draft", 88, HEAD))
            self.assertFalse(out["execution_reserved"])
            self.assertFalse(out["pr_reserved"])

    def test_not_ready_or_board_mode_never_reserves(self):
        for options in ({"work":"unknown"}, {"work":"resume"}, {"work":"blocked"},
                        {"state":"closed"}, {"authority":"workboard"}):
            self.assertEqual(self.reserve(**options)[0], 3)
        self.assertTrue(self.reserve()[1]["execution_reserved"])

    def test_scope_and_identity_cannot_restart_same_root(self):
        code, owner = self.reserve()
        self.assertEqual(code, 0)
        self.assertFalse(self.reserve(source="patrol", scope="node")[1]["execution_reserved"])
        self.assertFalse(self.reserve(root=dict(ROOT, issue=99))[1]["execution_reserved"])
        self.assertFalse(self.reserve(root=dict(ROOT, issue_id=9999))[1]["execution_reserved"])
        self.assertEqual(self.call("reserve", {"schema_version": 1, "authority":"fixed-local",
                         "source":"patrol", "root": ROOT, "scope":"chain", "workflow_revision":REV,
                         "issue_state":"open", "existing_work":"clear"}, journal_id="d"*64)[0], 3)
        self.assertEqual(self.call("init")[0], 3)

    def test_reconcile_unknown_and_wrong_receipts_stop(self):
        _, owner = self.reserve()
        self.assertEqual(self.call("reconcile", self.observed(owner))[0], 3)  # not prepared
        self.assertEqual(self.call("prepare", self.candidate(owner, owner_token="d"*64))[0], 3)
        self.assertEqual(self.call("prepare", self.candidate(owner, members=[43,42]))[0], 3)
        self.assertEqual(self.call("prepare", self.candidate(owner, remote_head="d"*40))[0], 3)
        self.assertEqual(self.admit(owner)[0], 0)
        self.assertTrue(self.call("prepare", self.candidate(owner))[1]["pr_reserved"])
        for changed in ({"status":"unknown"}, {"status":"none"}, {"status":"ambiguous"}, {"draft":False},
                        {"state":"closed"}, {"same_issue":False}, {"head":"d"*40}, {"base":"d"*40},
                        {"remote_head":"d"*40}, {"base_ref":"dev"}, {"head_repo_id":99}, {"base_repo_id":99},
                        {"branch":"idd/other"}, {"member_ids":{"42":1042,"43":9043}}, {"members":[42]}, {"member_states":{"42":"open","43":"closed"}}):
            code, out = self.call("reconcile", self.observed(owner, **changed))
            self.assertEqual(code, 3, (changed, out))
            self.assertFalse(out["execution_reserved"])
            self.assertFalse(out["pr_reserved"])
        self.assertEqual(self.call("reconcile", self.observed(owner))[0], 0)
        self.assertEqual(self.call("reconcile", self.observed(owner, pr_id=9999))[0], 3)
        self.assertEqual(self.call("reconcile", self.observed(owner, pr=89))[0], 3)

    def test_approval_and_exact_text_bind_entire_candidate_before_reservation(self):
        _, owner = self.reserve()
        self.assertEqual(self.admit(owner)[0],0)
        current = self.candidate(owner)
        changes = [
            {"approval":{"status":"missing","candidate_sha256":current["approval"]["candidate_sha256"]}},
            {"approval":{"status":"denied","candidate_sha256":current["approval"]["candidate_sha256"]}},
            {"approval":{"status":"approved","candidate_sha256":"d"*64}},
            {"head":"d"*40,"remote_head":"d"*40},
            {"base":"d"*40},
            {"title":"Different title"},
            {"body":"Different body, Refs #42 #43"},
            {"publication":dict(current["publication"],writer_id=20)},
            {"publication":dict(current["publication"],text_sha256="d"*64)},
        ]
        for change in changes:
            with self.subTest(change=change):
                code,result=self.call("prepare",dict(current,**change))
                self.assertEqual(code,3,result)
                self.assertFalse(result["pr_reserved"])
        code,out=self.call("prepare",current)
        self.assertEqual(code,0,out)
        self.assertTrue(out["pr_reserved"])
        for change in ({"observed_writer_id":20},{"observed_text_sha256":"d"*64},
                       {"publication":dict(current["publication"],writer_id=20)}):
            self.assertEqual(self.call("reconcile",self.observed(owner,**change))[0],3)
        self.assertEqual(self.call("reconcile",self.observed(owner))[0],0)
        self.assertEqual(self.call("prepare",self.candidate(owner))[0],3)

    def test_old_schema_never_resumes_or_reinitializes_unbound_publication(self):
        _,owner=self.reserve()
        self.assertEqual(self.admit(owner)[0],0)
        self.assertEqual(self.call("prepare",self.candidate(owner))[0],0)
        with sqlite3.connect(self.directory/"execution.sqlite3") as db:
            db.execute("PRAGMA user_version=1")
        self.assertEqual(self.call("reconcile",self.observed(owner))[0],3)
        self.assertEqual(self.call("init")[0],3)
        self.assertEqual(self.reserve()[0],3)

    def test_owned_child_blocks_dispatch_and_cannot_disappear_from_candidate(self):
        _, child_owner = self.reserve(source="patrol", root=CHILD)
        self.assertTrue(child_owner["execution_reserved"])
        _, root_owner = self.reserve()
        code, blocked = self.admit(root_owner)
        self.assertEqual(code, 3)
        self.assertEqual(blocked["blocked_member"], 43)
        self.assertFalse(blocked["execution_reserved"])
        self.assertEqual(self.call("prepare", self.candidate(root_owner))[0], 3)
        self.assertEqual(self.call("prepare", self.candidate(root_owner, members=[42]))[0], 3)
        self.assertEqual(self.call("prepare", self.candidate(root_owner, members=[42], blocked_members=[43]))[0], 0)
        obs = self.observed(root_owner, members=[42], blocked_members=[43], member_states={"42":"open"})
        code, result = self.call("reconcile", obs)
        self.assertEqual((code, result["blocked_members"]), (0, [43]))

    def test_admitted_child_cannot_be_claimed_by_patrol(self):
        _, owner = self.reserve()
        self.assertEqual(self.admit(owner)[0], 0)
        self.assertEqual(self.admit(owner)[0], 3)
        self.assertFalse(self.reserve(source="patrol", root=CHILD)[1]["execution_reserved"])
        self.assertEqual(self.call("prepare", self.candidate(owner, members=[42]))[0], 3)
        self.assertEqual(self.call("prepare", self.candidate(owner))[0], 0)

    def test_node_and_cap_are_not_bypassed(self):
        _, node = self.reserve(scope="node")
        self.assertEqual(self.admit(node)[0], 3)
        self.assertEqual(self.call("prepare", self.candidate(node, scope="node", members=[42,43]))[0], 3)
        self.assertEqual(self.call("prepare", self.candidate(node, scope="node", members=[42]))[0], 0)
        # Separate root in the same fixed authority: nine distinct child
        # admissions + root exhaust the canonical cap.
        _, chain = self.reserve(root=dict(ROOT, issue=99, issue_id=1099))
        for number in range(100,110):
            data = {"schema_version":1, "root":dict(ROOT,issue=99,issue_id=1099),
                    "run_id":chain["run_id"], "owner_token":chain["owner_token"],
                    "child":dict(ROOT,issue=number,issue_id=1000+number),
                    "issue_state":"open","existing_work":"clear"}
            self.assertEqual(self.call("admit", data)[0], 0 if number < 109 else 3)

    def test_missing_ledger_never_recreates_on_reserve(self):
        self.assertTrue(self.reserve()[1]["execution_reserved"])
        db = self.directory / "execution.sqlite3"
        db.unlink()
        self.assertEqual(self.reserve()[0], 3)
        self.assertFalse(db.exists())

    def test_real_isolated_workspace_one_branch_and_main_wip_unchanged(self):
        fixture = Path(os.environ["IDD_ONLINE_EXECUTION_GIT"])
        origin, main = fixture / "origin.git", fixture / "main"
        def git(*args):
            return subprocess.run(["git", *map(str, args)], check=True, capture_output=True, text=True).stdout.strip()
        (main / "tracked.txt").write_text("base\n")
        git("-C", main, "add", "tracked.txt")
        git("-C", main, "commit", "-qm", "base")
        git("-C", main, "remote", "add", "origin", origin)
        git("-C", main, "push", "-q", "origin", "main")
        base = git("-C", main, "rev-parse", "HEAD")
        (main / "tracked.txt").write_text("human WIP\n")
        (main / "untracked.txt").write_text("human untracked\n")
        before = git("-C", main, "status", "--porcelain")
        gate = threading.Barrier(2)
        draft = fixture / "draft.json"
        def lane(source):
            # Both see the same real bare origin clear and no fake-server PR.
            self.assertEqual(git("--git-dir", origin, "for-each-ref", "--format=%(refname:short)", "refs/heads/idd"), "")
            self.assertFalse(draft.exists())
            gate.wait(timeout=5)
            rc, owner = self.reserve(source=source)
            if not owner["execution_reserved"]:
                return rc, owner
            target = fixture / (source + "-worker")
            git("clone", "-q", origin, target)
            git("-C", target, "checkout", "-qb", owner["branch"])
            (target / "tracked.txt").write_text("worker\n")
            git("-C", target, "commit", "-qam", "solve")
            head = git("-C", target, "rev-parse", "HEAD")
            git("-C", target, "push", "-q", "origin", owner["branch"])
            remote = git("--git-dir", origin, "rev-parse", "refs/heads/" + owner["branch"])
            self.assertEqual(head, remote)
            self.assertEqual(self.admit(owner)[0], 0)
            rc, result = self.call("prepare", self.candidate(owner, base=base, head=head, remote_head=remote))
            self.assertEqual(rc, 0, result)
            self.assertTrue(result["pr_reserved"])
            with draft.open("x") as f:
                json.dump(self.observed(owner, base=base, head=head, remote_head=remote), f)
            # Response/report intentionally lost here.
            return 0, owner
        with ThreadPoolExecutor(2) as pool:
            results = list(pool.map(lane, ["intake", "patrol"]))
        self.assertCountEqual([code for code, _ in results], [0,3])
        winner = next(owner for _,owner in results if owner["execution_reserved"])
        self.assertEqual(sum((fixture / (s+"-worker")).exists() for s in ("intake","patrol")),1)
        self.assertEqual(git("--git-dir", origin, "for-each-ref", "--format=%(refname:short)", "refs/heads/idd"), winner["branch"])
        observed = json.loads(draft.read_text())
        observed["remote_head"] = git("--git-dir", origin, "rev-parse", "refs/heads/" + winner["branch"])
        self.assertEqual(self.reserve(source="named")[0], 3)
        code, receipt = self.call("reconcile", observed)
        self.assertEqual((code, receipt["pr"], receipt["head"]), (0, 88, observed["remote_head"]))
        self.assertFalse(self.call("prepare", self.candidate(winner, base=base, head=observed["head"], remote_head=observed["remote_head"]))[1]["pr_reserved"])
        self.assertEqual(git("-C", main, "branch", "--show-current"), "main")
        self.assertEqual(git("-C", main, "rev-parse", "HEAD"), base)
        self.assertEqual(git("-C", main, "status", "--porcelain"), before)
        self.assertEqual((main / "tracked.txt").read_text(), "human WIP\n")
        self.assertEqual((main / "untracked.txt").read_text(), "human untracked\n")


if __name__ == "__main__":
    unittest.main()
