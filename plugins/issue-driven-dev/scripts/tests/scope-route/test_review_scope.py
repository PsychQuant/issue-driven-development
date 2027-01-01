"""Actual chain PR review source; fake gh exposes observations, real isolated git."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SKILL = ROOT.parent / "skills/idd-verify/SKILL.md"
HELPER = ROOT / "chain-review-scope.py"


class ReviewScope(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(dir=os.environ["IDD_SCOPE_GIT_FIXTURE"])
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.cwd = self.root / "repo"
        shutil.copytree(Path(os.environ["IDD_SCOPE_GIT_FIXTURE"]) / "template", self.cwd)
        self.git("commit", "--allow-empty", "-m", "base")
        self.base = self.git("rev-parse", "HEAD")
        self.git("checkout", "-b", "idd/chain-42-test")
        (self.cwd / "proof").write_text("fixture\n")
        self.git("add", "proof")
        self.git("commit", "-m", "partial #42 #43")
        self.head = self.git("rev-parse", "HEAD")
        self.git("checkout", "--detach", self.head)
        self.snapshot = self.root / "snapshot.json"
        self.observation = self.root / "pr.json"
        self.fakebin = self.root / "bin"
        self.fakebin.mkdir()
        gh = self.fakebin / "gh"
        gh.write_text("""#!/bin/sh
if [ "$1" = api ]; then
  case "$2" in
    repos/o/r) cat "$MEMBERS/repo.json";;
    repos/o/r/issues/*) cat "$MEMBERS/${2##*/}.json";;
    *) exit 91;;
  esac
elif [ "$1 $2 $3 $4 $5" = 'pr view 9 --repo o/r' ]; then
  cat "$OBSERVATION"
else exit 91; fi
""")
        gh.chmod(0o700)
        self.env = dict(os.environ, PATH=str(self.fakebin)+":"+os.environ["PATH"], OBSERVATION=str(self.observation))
        self.members = self.root / "members"
        self.members.mkdir()
        self.env["MEMBERS"] = str(self.members)
        (self.members / "repo.json").write_text(json.dumps({"id": 100, "full_name": "o/r", "url": "https://api.github.com/repos/o/r"}))
        for n in (42, 43, 44, 45):
            self.save_member(n)
        self.pr = {"number": 9, "state": "OPEN", "headRefName": "idd/chain-42-test",
                   "baseRefName": "main", "baseRefOid": self.base, "headRefOid": self.head,
                   "body": self.body()}
        self.save()

    def save_member(self, n, **updates):
        obj = {"id": 1000+n, "number": n, "state": "open", "title": f"Member {n}",
               "body": f"Requirement {n}", "repository_url": "https://api.github.com/repos/o/r",
               "updated_at": "2027-01-01T10:00:00Z"}
        obj.update(updates)
        (self.members / f"{n}.json").write_text(json.dumps(obj))

    def test_member_source_identity_and_body_changes_same_head_hold(self):
        result = self.freeze()
        self.assertEqual(result["repo_id"], 100)
        self.assertEqual([x["number"] for x in result["member_sources"]], [42,43,44,45])
        for n, changed in ((44, {"body":"new requirement"}), (43, {"id":777}),
                           (45, {"state":"closed"}), (42, {"title":"new title"})):
            with self.subTest(member=n, changed=changed):
                self.save_member(n, **changed)
                self.assertNotEqual(self.run_helper("check").returncode, 0)
                self.save_member(n)
        self.assertEqual(self.run_helper("check").returncode, 0)
        repo = self.members / "repo.json"
        old = json.loads(repo.read_text())
        repo.write_text(json.dumps(dict(old, id=9999)))
        self.assertNotEqual(self.run_helper("check").returncode, 0)
        repo.write_text(json.dumps(old))
        (self.members / "44.json").unlink()
        self.assertNotEqual(self.run_helper("check").returncode, 0)

    def test_bad_observation_refuses(self):
        for changed in ({"id":True}, {"number":99}, {"repository_url":"https://api.github.com/repos/wrong/r"},
                        {"pull_request":{}}, {"body":7}, {"state":"unknown"}):
            with self.subTest(changed=changed):
                self.save_member(44, **changed)
                self.snapshot.unlink(missing_ok=True)
                self.assertNotEqual(self.run_helper().returncode, 0)
                self.assertFalse(self.snapshot.exists())
        self.save_member(44)

    def test_materialized_requirements_are_actual_snapshot_inputs(self):
        self.freeze()
        got = self.run_helper("materialize")
        self.assertEqual(got.returncode, 0, got.stderr)
        context = self.root / "context.md"
        text = context.read_text()
        for n in (42,43,44):
            self.assertIn(f"Requirement {n}", text)
        self.assertNotIn("Requirement 45", text)
        # The real Step 1 issue-fetch block must not overwrite canonical
        # content or make another moving porcelain read for a chain.
        block = SKILL.read_text().split("# 取 issue：Chain PR", 1)[1].split("\n```", 1)[0]
        block = "# 取 issue：Chain PR" + block
        for shell in ("bash", "zsh"):
            if shutil.which(shell):
                got = subprocess.run([shell, "-c", "set -eu\n" + block],
                                     env=dict(self.env, INPUT_SOURCE="pr", CHAIN_KIND="chain",
                                              VERIFY_DIR=str(self.root), REFD_ISSUES="42 43 44",
                                              CLAUDE_PLUGIN_ROOT=str(ROOT.parent), GITHUB_REPO="o/r"),
                                     capture_output=True, text=True)
                self.assertEqual(got.returncode, 0, got.stderr)
                self.assertEqual(context.read_text(), text)
        self.assertEqual(self.run_helper("check-inputs").returncode, 0)
        context.write_text(text.replace("Requirement 44", "injected stale requirement"))
        self.assertNotEqual(self.run_helper("check-inputs").returncode, 0)
        context.write_text(text)
        (self.root/"issue_43.json").write_text('{"title":"changed","body":"changed"}')
        self.assertNotEqual(self.run_helper("check-inputs").returncode, 0)

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.cwd), *args], text=True, stderr=subprocess.STDOUT).strip()

    def body(self):
        return f"""Refs #42 #43

## All admitted members (node status, not aggregate)

| Issue | Root | Node phase | Latest matching commit in candidate range |
|---|---|---|---|
| #42 | 42 | verified | {self.head} |
| #43 | 42 | failed | {self.head} |
| #44 | 42 | not-run | none |
| #45 | 42 | meeting | none |

## Review status

**Review target (unverified)**: {self.base}..{self.head}
"""

    def save(self):
        self.observation.write_text(json.dumps(self.pr))

    def run_helper(self, mode="freeze", *args):
        return subprocess.run(["python3", "-I", str(HELPER), mode, "--directory", str(self.cwd),
                               "--repo", "o/r", "--pr", "9", "--snapshot", str(self.snapshot), *args],
                              env=self.env, text=True, capture_output=True)

    def freeze(self):
        got = self.run_helper()
        self.assertEqual(got.returncode, 0, got.stdout+got.stderr)
        return json.loads(got.stdout)

    def test_all_code_members_even_not_in_refs_and_noncode_not_promoted(self):
        result = self.freeze()
        self.assertEqual(result["code_members"], [42, 43, 44])
        self.assertEqual(result["noncode_members"], [45])
        self.assertEqual(result["held_members"], [43, 44])
        self.assertEqual(result["base"], self.base)
        self.assertEqual(result["head"], self.head)
        self.assertFalse(result["review_pass"])

    def test_subsequent_body_edit_same_head_refuses(self):
        self.freeze()
        self.pr["body"] = self.pr["body"].replace("| #44 | 42 | not-run | none |\n", "")
        self.save()
        self.assertNotEqual(self.run_helper("check").returncode, 0)

    def test_remote_head_moved_refuses_even_if_local_checkout_same(self):
        self.freeze()
        self.pr["headRefOid"] = self.base
        self.save()
        self.assertNotEqual(self.run_helper("check").returncode, 0)

    def test_missing_manifest_on_chain_branch_refuses(self):
        self.pr["body"] = "Refs #42\n"
        self.save()
        self.assertNotEqual(self.run_helper().returncode, 0)

    def test_ordinary_named_group_unchanged(self):
        self.pr["headRefName"] = "idd/42-group"
        self.pr["body"] = "Refs #42 #43\n"
        self.save()
        self.assertEqual(self.freeze()["kind"], "ordinary")

    def test_wrong_root_duplicate_and_wrong_candidate_refuse(self):
        for body in (self.body().replace("43 | 42 |", "43 | 97 |"),
                     self.body().replace("| #45 | 42 | meeting | none |", f"| #45 | 42 | meeting | none |\n| #42 | 42 | verified | {self.head} |"),
                     self.body().replace(f"{self.base}..{self.head}",f"{self.head}..{self.head}")):
            with self.subTest(body=body):
                self.pr["body"] = body
                self.save()
                self.assertNotEqual(self.run_helper().returncode, 0)

    def test_base_tip_move_same_merge_base_refuses(self):
        self.freeze()
        self.git("checkout", "main")
        self.git("commit", "--allow-empty", "-m", "new base")
        self.pr["baseRefOid"] = self.git("rev-parse", "HEAD")
        self.save()
        self.git("checkout", "--detach", self.head)
        self.assertNotEqual(self.run_helper("check").returncode, 0)

    def test_report_requires_every_code_member_and_no_held_pass(self):
        spec = importlib.util.spec_from_file_location("chain_review_scope", HELPER)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        snap = self.freeze()
        gate = {"verdict": "FAIL", "status": "not_clean"}
        def report(members=(42,43,44), noncode="#45", held="#43, #44", coverage="2 / 3"):
            result = (f"<p>Non-code members: {noncode}</p><p>Held members: {held}</p>"
                      f"<p>Verified scope: #42, #43, #44</p><p>{coverage} requirements addressed</p>")
            for n in members:
                result += f"<h3>#{n} — fixture</h3><p><strong>Requirements coverage</strong>: {int(n!=44)}/1 addressed</p>"
            return result
        module.validate_report_scope(snap, report(), gate)
        for html in (report((42,43)), report((42,43,44,45)), report((42,42,44)),
                     report(noncode="none"), report(held="none"), report(coverage="3 / 3"),
                     report().replace("<h3>#44", "<pre><h3>#44").replace("0/1 addressed</p>", "0/1 addressed</p></pre>")):
            with self.subTest(html=html):
                with self.assertRaises(ValueError):
                    module.validate_report_scope(snap, html, gate)
        with self.assertRaises(ValueError):
            module.validate_report_scope(snap, report(), {"verdict": "PASS", "status": "clean"})
        # A completed candidate with complete per-member coverage may be
        # reviewed, but the actual independent engine remains a separate gate.
        ready = dict(snap, held_members=[])
        clean = report(held="none", coverage="3 / 3").replace("0/1 addressed", "1/1 addressed")
        complete = {"verdict": "PASS", "status": "clean", "process_gaps": False,
                    "cross_model": "completed", "severity_checked": True,
                    "reviewers_complete": True, "rejected": 0, "high_follow_up": 0}
        module.validate_report_scope(ready, clean, complete)
        for key, value in (("cross_model", "not run"), ("process_gaps", True),
                           ("reviewers_complete", False), ("rejected", 1), ("high_follow_up", 1)):
            with self.subTest(key=key):
                with self.assertRaises(ValueError):
                    module.validate_report_scope(ready, clean, dict(complete, **{key:value}))

    def test_actual_route_refuses_subset_option_and_dispatches_all_code(self):
        text = SKILL.read_text()
        block = text.split("### Step 0.7:",1)[1].split("```bash\n",1)[1].split("\n```",1)[0]
        script = """
set -eu
CWD=$1
CLAUDE_PLUGIN_ROOT=$2
VERIFY_DIR=$3
GITHUB_REPO=o/r
PR=9
USER_ISSUES=42
AskUserQuestion() { echo unexpected-question; exit 1; }
""" + block + '\nprintf "scope=%s\\n" "$REFD_ISSUES"'
        for shell in ("bash", "zsh"):
            if not shutil.which(shell):
                continue
            with self.subTest(shell=shell):
                folder = self.root / shell
                folder.mkdir()
                got = subprocess.run([shell, "-c", script, "_", str(self.cwd), str(ROOT.parent),
                                      str(folder)], env=self.env, text=True, capture_output=True)
                self.assertEqual(got.returncode, 0, got.stdout+got.stderr)
                self.assertIn("scope=42 43 44", got.stdout)
                self.assertNotIn("unexpected-question", got.stdout)

    def test_manifest_cannot_omit_declared_ref(self):
        self.pr["body"] = self.body().replace("| #43 | 42 | failed | "+self.head+" |\n","")
        self.save()
        self.assertNotEqual(self.run_helper().returncode, 0)

    def test_actual_post_block_stops_before_egress_when_body_moves(self):
        self.freeze()
        self.pr["body"] = self.body().replace("| #44 | 42 | not-run | none |\n", "")
        self.save()
        self.assert_post_held("PR review scope changed since freeze")

    def test_actual_post_block_stops_before_egress_when_member_moves(self):
        self.freeze()
        self.save_member(44, body="new acceptance")
        self.assert_post_held("PR review scope changed since freeze")

    def test_actual_post_block_stops_if_materialized_context_changes(self):
        self.freeze()
        got = self.run_helper("materialize")
        self.assertEqual(got.returncode, 0, got.stderr)
        path = self.root / "context.md"
        path.write_text(path.read_text() + "\nstale context\n")
        self.assert_post_held("canonical chain requirements inputs changed", materialized=True)

    def assert_post_held(self, reason, materialized=False):
        round_dir = self.root / "round"
        round_dir.mkdir()
        (round_dir / "pointer_template.md").write_text("pointer to __MASTER_URL__\n")
        shutil.copy2(self.snapshot, round_dir / "pr-review-scope.json")
        if materialized:
            for name in ["context.md", "chain-review-inputs.json", "issue_42.json", "issue_43.json", "issue_44.json"]:
                shutil.copy2(self.root / name, round_dir / name)
        stub = self.root / "plugin" / "scripts"
        stub.mkdir(parents=True)
        shutil.copy2(HELPER, stub / HELPER.name)
        shutil.copy2(ROOT / "issue-ref.py", stub / "issue-ref.py")
        shutil.copytree(ROOT / "lib", stub / "lib")
        # Isolate the upstream canonical report gate here: a completed check
        # can still become stale before the actual egress block.
        (stub / "verify-round.py").write_text("raise SystemExit(0)\n")
        (stub / "gh-egress.sh").write_text('printf "egress called\\n" > "$POST_RECEIPT"\n')
        receipt = self.root / "posted"
        script = """
set -eu
CWD=$1
CLAUDE_PLUGIN_ROOT=$2
VERIFY_DIR=$3
GITHUB_REPO=o/r
PR=9
REFD_ISSUES='42 43 44'
FROZEN_SHA=$4
BASE_SHA=$5
SCRUB_LEVEL=warn
""" + SKILL.read_text().split("#### PR mode（v2.37.0+）",1)[1].split("```bash\n",1)[1].split("\n```",1)[0]
        got = subprocess.run(["bash", "-c", script, "_", str(self.cwd), str(stub.parent), str(round_dir),
                              self.head, self.base], env=dict(self.env, POST_RECEIPT=str(receipt)),
                             text=True,capture_output=True)
        self.assertFalse(receipt.exists(), "canonical egress executed despite changed source")
        self.assertNotEqual(got.returncode, 0)
        self.assertIn(reason, got.stderr)

    def test_closed_code_member_cannot_be_treated_as_ready(self):
        self.save_member(42, state="closed")
        self.assertEqual(self.freeze()["held_members"], [42,43,44])

    def test_skill_consumes_frozen_scope_and_checks_before_publication(self):
        text = SKILL.read_text()
        route = text.split("### Step 0.7:",1)[1].split("### Step 0.8:",1)[0]
        source = text.split("### Step 1:",1)[1].split("### Step 1.5:",1)[0]
        post = text.split("#### PR mode（v2.37.0+）",1)[1].split("Pointer template:",1)[0]
        self.assertIn("chain-review-scope.py", route)
        self.assertIn("code_members", route)
        self.assertIn('chain-review-scope.py" materialize', source)
        self.assertIn('chain-review-scope.py" check-inputs', post.split("MASTER_URL=",1)[0])
        dispatch = text.split("### Step 2: 平行啟動",1)[1].split("#### 2a.",1)[0]
        self.assertIn('chain-review-scope.py" check-inputs', dispatch)

if __name__ == "__main__":
    unittest.main()
