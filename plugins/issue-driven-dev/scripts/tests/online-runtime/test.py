"""Exercise the public offline planning and handoff interface, not host credentials."""
from pathlib import Path
import json
import os
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "online-runtime.py"
REV, BASE, HEAD, NEXT = (char * 40 for char in "abcd")
CAPS = ["repo_read", "repo_write", "isolated_checkout", "test_runner",
        "dispatch", "independent_review", "cross_model_review", "spec_tool",
        "egress_gate", "publish_gate", "durable_state", "human_present", "chain_executor"]


def request(runtime="dot", mode="auto", interaction="unattended", **overrides):
    caps = {key: "available" for key in CAPS}
    caps["human_present"] = "unavailable"
    caps.update(overrides)
    return {"schema_version": 1, "runtime": runtime, "mode": mode,
            "interaction": interaction, "spec_required": True, "capabilities": caps}


def call(command, packet):
    p = subprocess.run([sys.executable, "-I", str(SCRIPT), command],
                       input=json.dumps(packet), text=True, capture_output=True)
    return p.returncode, json.loads(p.stdout) if p.stdout else None, p.stderr


class Contract(unittest.TestCase):
    def plan(self, packet, rc=0):
        code, out, err = call("plan", packet)
        self.assertEqual(code, rc, err)
        self.assertIsNotNone(out, err)
        return out

    def test_profiles_use_same_online_contract(self):
        for runtime in ("claude", "codex", "dot"):
            with self.subTest(runtime=runtime):
                out = self.plan(request(runtime=runtime))
                self.assertEqual(out["mode"], "multi")
                self.assertEqual(out["environment"], "online")
                self.assertEqual(out["path"], "pr")
                self.assertFalse(out["merge"])
                self.assertFalse(out["close"])
                self.assertEqual(out["status"], "ready")
                self.assertFalse(out["verified"])

    def test_scope_defaults_chain_independently_of_agent_mode(self):
        for mode in ("single", "multi", "auto"):
            out = self.plan(request(mode=mode))
            self.assertEqual(out["scope"], "chain")
            self.assertEqual(out["max_issues"], 10)
            self.assertFalse(out["merge"])

    def test_node_runs_without_chain_executor(self):
        packet = request(chain_executor="unavailable")
        packet["scope"] = "node"
        out = self.plan(packet)
        self.assertEqual(out["scope"], "node")
        self.assertEqual(out["max_issues"], 1)

    def test_chain_does_not_silently_fall_back_to_node(self):
        for state in ("unavailable", "unknown"):
            out = self.plan(request(chain_executor=state), rc=3)
            self.assertEqual(out["scope"], "chain")
            self.assertIn("chain_executor", out["blockers"])

    def test_invalid_scope_is_rejected(self):
        packet = request()
        packet["scope"] = "rest"
        self.assertEqual(call("plan", packet)[0], 2)

    def test_single_is_not_a_lesser_gate(self):
        out = self.plan(request(dispatch="unavailable", independent_review="unavailable", cross_model_review="unavailable"))
        self.assertEqual(out["mode"], "single")
        self.assertEqual(out["status"], "ready")
        self.assertEqual(out["review"], "pending-independent")
        self.assertFalse(out["verified"])

    def test_requested_single_never_dispatches(self):
        out = self.plan(request(mode="single"))
        self.assertFalse(out["dispatch"])
        self.assertEqual(out["review"], "pending-independent")

    def test_requested_multi_cannot_silently_downgrade(self):
        out = self.plan(request(mode="multi", dispatch="unavailable"), rc=3)
        self.assertEqual(out["mode"], "multi")
        self.assertIn("dispatch", out["blockers"])

    def test_auto_unknown_dispatch_not_assumed(self):
        out = self.plan(request(dispatch="unknown"))
        self.assertEqual(out["mode"], "single")
        self.assertFalse(out["dispatch"])

    def test_attendance_independent_of_dispatch(self):
        out = self.plan(request(mode="single", interaction="attended", human_present="available"))
        self.assertEqual(out["interaction"], "attended")
        out = self.plan(request(interaction="attended"), rc=3)
        self.assertIn("human_present", out["blockers"])

    def test_connector_read_is_not_write_authorization(self):
        out = self.plan(request(repo_write="unavailable", isolated_checkout="unavailable",
                                test_runner="unknown", egress_gate="unknown", publish_gate="unavailable"), rc=3)
        self.assertEqual(out["status"], "diagnosis-only")
        self.assertFalse(out["publish_candidate"])
        self.assertTrue(set(["repo_write", "isolated_checkout", "test_runner", "egress_gate", "publish_gate"]).issubset(out["blockers"]))

    def test_required_spec_and_durable_state(self):
        out = self.plan(request(spec_tool="unknown", durable_state="unavailable"), rc=3)
        self.assertIn("spec_tool", out["blockers"])
        self.assertIn("durable_state", out["blockers"])
        packet = request(spec_tool="unavailable")
        packet["spec_required"] = False
        out = self.plan(packet)
        self.assertEqual(out["status"], "ready")
        self.assertFalse(out["verified"])

    def test_missing_capability_unknown_fail_closed(self):
        packet = request()
        del packet["capabilities"]["repo_read"]
        out = self.plan(packet, rc=3)
        self.assertIn("repo_read", out["blockers"])
        self.assertEqual(out["status"], "blocked")

    def test_independent_and_cross_model_are_separate(self):
        out = self.plan(request(cross_model_review="unavailable"))
        self.assertEqual(out["mode"], "multi")
        self.assertEqual(out["review"], "pending-cross-model")
        self.assertFalse(out["verified"])

    def test_unknown_profile_or_forged_boolean_rejected(self):
        for packet in (request(runtime="auto"), request(dispatch=True), request(typo="available")):
            with self.subTest(packet=packet):
                rc, out, _ = call("plan", packet)
                self.assertEqual(rc, 2)
                self.assertIsNone(out)


def handoff():
    receipt = {"schema_version": 1, "repo": "owner/repo", "issue": 988, "pr": 19,
               "workflow_revision": REV, "base": BASE, "head": HEAD,
               "mode": "single", "interaction": "unattended", "scope": "node", "members": [988],
               "review": "pending-independent", "test_status": "passed", "evidence": "local-tests-13"}
    current = {"repo": "owner/repo", "issue": 988, "pr": 19, "workflow_revision": REV,
               "base": BASE, "head": HEAD, "state": "open", "draft": True, "issue_state": "open",
               "same_issue": True, "scope": "node", "members": [988], "member_states": {"988": "open"}}
    return {"receipt": receipt, "current": current}


class Handoff(unittest.TestCase):
    def run_check(self, packet, expected):
        rc, out, err = call("handoff", packet)
        self.assertEqual(rc, expected, err)
        self.assertIsNotNone(out, err)
        self.assertFalse(out["verified"])
        return out

    def test_exact_same_draft_review_resume(self):
        out = self.run_check(handoff(), 0)
        self.assertEqual(out["status"], "resume-review")
        self.assertFalse(out["new_pr"])
        self.assertFalse(out["merge"])

    def test_stale_head_base_revision_refuse(self):
        for field in ("head", "base", "workflow_revision"):
            with self.subTest(field=field):
                p = handoff()
                p["current"][field] = NEXT
                self.assertEqual(self.run_check(p, 3)["status"], "blocked")

    def test_wrong_repo_issue_pr_or_state_refuse(self):
        for field, value in (("repo", "other/repo"), ("issue", 989), ("pr", 20),
                             ("issue_state", "closed"), ("state", "closed"),
                             ("draft", False), ("same_issue", False)):
            with self.subTest(field=field):
                p = handoff()
                p["current"][field] = value
                self.assertEqual(self.run_check(p, 3)["status"], "blocked")

    def test_chain_resume_binds_all_members(self):
        p = handoff()
        p["receipt"].update(scope="chain", members=[988, 989])
        p["current"].update(scope="chain", members=[988, 989], member_states={"988": "open", "989": "open"})
        self.assertEqual(self.run_check(p, 0)["status"], "resume-review")
        p["current"]["member_states"]["989"] = "closed"
        self.assertIn("member_states", self.run_check(p, 3)["blockers"])

    def test_chain_resume_cannot_drop_or_add_members(self):
        p = handoff()
        p["receipt"].update(scope="chain", members=[988, 989])
        p["current"].update(scope="chain", members=[988], member_states={"988": "open"})
        self.assertIn("members", self.run_check(p, 3)["blockers"])

    def test_chain_limit_and_missing_member_state_fail_closed(self):
        p = handoff()
        p["receipt"].update(scope="chain", members=list(range(988, 999)))
        self.assertEqual(call("handoff", p)[0], 2)
        p = handoff()
        p["current"]["member_states"] = {}
        self.assertEqual(call("handoff", p)[0], 2)

    def test_membership_scope_change_blocks(self):
        p = handoff()
        p["current"]["scope"] = "chain"
        self.assertIn("scope", self.run_check(p, 3)["blockers"])

    def test_unknown_child_state_never_resumes(self):
        p = handoff()
        p["receipt"].update(scope="chain", members=[988, 989])
        p["current"].update(scope="chain", members=[988, 989], member_states={"988": "open", "989": "unknown"})
        self.assertIn("member_states", self.run_check(p, 3)["blockers"])

    def test_node_cannot_include_child(self):
        p = handoff()
        p["receipt"]["members"] = [988, 989]
        self.assertEqual(call("handoff", p)[0], 2)

    def test_failed_tests_resume_tests_not_review(self):
        p = handoff()
        p["receipt"]["test_status"] = "failed"
        out = self.run_check(p, 0)
        self.assertEqual(out["status"], "resume-tests")
        self.assertFalse(out["new_pr"])

    def test_real_local_branch_moved_after_receipt(self):
        # Use a throwaway bare origin, not a user's repository or network.
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
            env.update(HOME=tmp, XDG_CONFIG_HOME=tmp, GIT_CONFIG_NOSYSTEM="1",
                       GIT_CONFIG_GLOBAL=str(root / "empty-config"),
                       GIT_AUTHOR_NAME="fixture", GIT_AUTHOR_EMAIL="fixture@example.invalid",
                       GIT_COMMITTER_NAME="fixture", GIT_COMMITTER_EMAIL="fixture@example.invalid")
            origin, work = root / "origin.git", root / "work"
            def git(*args):
                return subprocess.run(["git", *map(str, args)], env=env, check=True,
                                      capture_output=True, text=True).stdout.strip()
            git("init", "-q", "--bare", "-b", "main", origin)
            git("init", "-q", "-b", "main", work)
            (work / "a.txt").write_text("base\n")
            git("-C", work, "add", "a.txt")
            git("-C", work, "commit", "-qm", "base")
            git("-C", work, "remote", "add", "origin", origin)
            git("-C", work, "push", "-q", "origin", "main")
            base = git("-C", work, "rev-parse", "HEAD")
            git("-C", work, "checkout", "-qb", "idd/988-fixture")
            (work / "a.txt").write_text("first\n")
            git("-C", work, "commit", "-qam", "first")
            git("-C", work, "push", "-q", "origin", "idd/988-fixture")
            head = git("--git-dir", origin, "rev-parse", "refs/heads/idd/988-fixture")
            packet = handoff()
            for key in ("receipt", "current"):
                packet[key].update(base=base, head=head)
            self.assertEqual(self.run_check(packet, 0)["status"], "resume-review")
            (work / "a.txt").write_text("later\n")
            git("-C", work, "commit", "-qam", "later")
            git("-C", work, "push", "-q", "origin", "idd/988-fixture")
            packet["current"]["head"] = git("--git-dir", origin, "rev-parse", "refs/heads/idd/988-fixture")
            self.assertIn("head", self.run_check(packet, 3)["blockers"])
            self.assertEqual(git("--git-dir", origin, "rev-parse", "refs/heads/main"), base)

    def test_forged_verified_or_digest_refused(self):
        for key, value in (("review", "verified"), ("head", "abc"), ("issue", True)):
            with self.subTest(key=key):
                p = handoff()
                p["receipt"][key] = value
                rc, out, _ = call("handoff", p)
                self.assertEqual(rc, 2)
                self.assertIsNone(out)


def intake():
    request_id, payload = "a" * 64, "b" * 64
    return {
        "schema_version": 1, "repo": "owner/repo",
        "request_id": request_id, "payload_sha256": payload,
        "approval": {"status": "approved", "repo": "owner/repo",
                     "request_id": request_id, "payload_sha256": payload},
        "lookup": {"status": "none", "repo": "owner/repo", "request_id": request_id,
                   "issue": None, "issue_state": None, "payload_sha256": None},
    }


class Intake(unittest.TestCase):
    def route(self, packet, code):
        rc, out, err = call("intake", packet)
        self.assertEqual(rc, code, err)
        self.assertIsNotNone(out)
        self.assertFalse(out["create_authorized"])
        self.assertFalse(out["verified"])
        return out

    def test_confirmed_direct_request_can_enter_canonical_create(self):
        out = self.route(intake(), 0)
        self.assertEqual(out["status"], "create-candidate")
        self.assertIsNone(out["issue"])

    def test_payload_or_repo_approval_mismatch_blocks(self):
        for field, value in (("payload_sha256", "c" * 64), ("repo", "other/repo"),
                             ("request_id", "c" * 64), ("status", "missing"),
                             ("status", "denied")):
            with self.subTest(field=field):
                p = intake()
                p["approval"][field] = value
                self.assertEqual(self.route(p, 3)["status"], "blocked")

    def test_lost_response_resume_same_issue_without_second_create(self):
        packet = intake()
        packet["lookup"].update(status="unique", issue=42, issue_state="open", payload_sha256=packet["payload_sha256"])
        out = self.route(packet, 0)
        self.assertEqual(out["status"], "resume-existing")
        self.assertEqual(out["issue"], 42)

    def test_same_request_marker_with_different_payload_blocks(self):
        p = intake()
        p["lookup"].update(status="unique", issue=42, issue_state="open", payload_sha256="d" * 64)
        self.assertEqual(self.route(p, 3)["status"], "blocked")

    def test_unknown_ambiguous_or_closed_lookup_blocks(self):
        for state in ("unknown", "ambiguous", "closed", "wrong-repo"):
            with self.subTest(state=state):
                p = intake()
                if state == "closed":
                    p["lookup"].update(status="unique", issue=42, issue_state="closed", payload_sha256=p["payload_sha256"])
                elif state == "wrong-repo":
                    p["lookup"]["repo"] = "another/repo"
                else:
                    p["lookup"]["status"] = state
                self.assertEqual(self.route(p, 3)["status"], "blocked")

if __name__ == "__main__":
    unittest.main(verbosity=2)
