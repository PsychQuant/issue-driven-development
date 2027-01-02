"""Execute the production spawn admission block against synthetic manifests."""
import json
from pathlib import Path
import subprocess
import tempfile
import unittest

SKILL = Path(__file__).resolve().parents[3] / "skills" / "idd-all-chain" / "SKILL.md"


def spawn(number, kind="sister-bug", root_id=42, same_file=False, same_skill=False):
    return {"issue_number": number, "spawn_kind": kind, "root_id": root_id,
            "same_file_as_root": same_file, "same_skill_as_root": same_skill}


class Admission(unittest.TestCase):
    def run_block(self, entries, initial=None, depth=0):
        text = SKILL.read_text()
        block = text.split("  # Read newly added manifest entries (PRE_LEN .. now)\n", 1)[1].split("\ndone\n\necho", 1)[0]
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "manifest.json"
            path.write_text(json.dumps({"spawned": entries}))
            admitted = initial or [42, 50]
            assignments = " ".join(f"[{number}]=42" for number in admitted)
            script = f"""
set -eu
MANIFEST=$1
PRE_LEN=0
CURRENT=42
CURRENT_ROOT=42
TRAVERSAL=bfs
CHAIN_MAX_DEPTH=3
CHAIN_MAX_ISSUES=10
declare -A ROOT_ID_MAP=({assignments})
declare -A DEPTH_MAP=([42]={depth})
declare -A PROCESSED=([42]=verified)
QUEUE=(50)
{block}
printf 'QUEUE=%s\\n' "${{QUEUE[*]}}"
"""
            result = subprocess.run(["bash", "-c", script, "_", str(path)],
                                    text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            return result.stdout

    def test_deduplicates_roots_and_pending_children_and_rejects_upstream(self):
        out = self.run_block([spawn(42), spawn(50), spawn(51), spawn(51),
                              spawn(52, "upstream-tracking", same_file=True)])
        self.assertIn("QUEUE=50 51\n", out)

    def test_wrong_root_and_malformed_members_not_admitted(self):
        out = self.run_block([spawn(53, root_id=99), spawn("54"),
                              spawn(55, "invented-kind", same_skill=True),
                              spawn(56, same_file="true"), spawn(57)])
        self.assertIn("QUEUE=50 57\n", out)

    def test_already_admitted_including_purged_members_counts_toward_cap(self):
        out = self.run_block([spawn(51), spawn(52)],
                             initial=[42, 50, 100, 101, 102, 103, 104, 105, 106])
        self.assertIn("QUEUE=50 51\n", out)

    def test_child_fresh_work_gate_blocks_closed_unknown_and_claimed(self):
        text = SKILL.read_text()
        # Execute the production guard (no GitHub traffic). The fake reader
        # provides observations only; the branch decision is production code.
        guard = text.split("  # Use the canonical REST issue read and check-existing-work.sh (Step 0.4.1).\n", 1)[1].split("  # Capture pre-invocation manifest length", 1)[0]
        with tempfile.TemporaryDirectory() as d:
            stub = Path(d) / "scripts"
            stub.mkdir()
            (stub / "check-existing-work.sh").write_text("""#!/usr/bin/env bash
case "$4" in 51) V=clear;; 52) V=clear;; 53) V=unknown;; 54) V=resume;; esac
printf '{"issues":{"%s":{"verdict":"%s"}}}' "$4" "$V"
""")
            script = """
set -eu
FRONTDOOR=1
GITHUB_REPO=o/r
CWD=/tmp
CLAUDE_PLUGIN_ROOT=$1
declare -A PROCESSED=() FAIL_ROOTS=()
FAILED_ROOTS=""
FAILED_AT=()
gh() {
  case "$2" in *52) echo closed ;; *) echo open ;; esac
}
for CURRENT in 51 52 53 54; do
  CURRENT_ROOT=$CURRENT
""" + guard + """
  echo "DISPATCH=$CURRENT"
done
"""
            result = subprocess.run(["bash", "-c", script, "_", d], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("DISPATCH=51", result.stdout)
            for n in (52, 53, 54):
                self.assertIn(f"#{n} blocked before dispatch", result.stdout)
                self.assertNotIn(f"DISPATCH={n}", result.stdout)

    def test_review_flag_is_sufficient_without_prior_frontdoor_shell(self):
        text = SKILL.read_text()
        block = text.split("# Compose review-state checklist line", 1)[1].split("PR_BODY=$(cat <<EOF", 1)[0]
        block = "# Compose review-state checklist line" + block
        # Bash and zsh use different associative-array key syntax. Exercise
        # both with no FRONTDOOR variable, as a separate Bash call would.
        import shutil
        for shell in ("bash", "zsh"):
            if shutil.which(shell) is None:
                continue
            for flag, failed in (("--review", False), ("", True), ("", False)):
                with self.subTest(shell=shell, flag=flag, failed=failed):
                    script = """
set -u
unset FRONTDOOR
REVIEW_FLAG=$1
REFS_LIST='#42'
declare -A PROCESSED=() FAIL_ROOTS=()
PROCESSED[42]=verified
CHAINED_ORDER=(42)
FAILED_ROOTS=''
if [ "$2" = yes ]; then
  PROCESSED[57]=failed
  FAIL_ROOTS[42]=1
  FAILED_ROOTS='#42'
fi
""" + block + """
printf '%s\n%s\n' "$REVIEW_CHECKLIST_LINE" "$REVIEW_COUNTS"
"""
                    p = subprocess.run([shell, "-c", script, "_", flag, "yes" if failed else "no"],
                                       capture_output=True, text=True)
                    self.assertEqual(p.returncode, 0, p.stderr)
                    self.assertIn("Pending: exact cluster-head review", p.stdout)
                    self.assertNotIn("[x] Diagnose", p.stdout)
                    if failed:
                        self.assertIn("#57", p.stdout)

    def test_chain_pr_handoff_names_unverified_exact_range_and_every_admitted_member(self):
        """Actual Phase 3 shell block, local bare origin only; no fake PASS."""
        import os
        import shutil
        fixture = Path(os.environ["IDD_SCOPE_GIT_FIXTURE"])
        block = SKILL.read_text().split("### Phase 3: Open cluster PR", 1)[1].split("```bash\n", 1)[1].split("\n```", 1)[0]
        for shell in ("bash", "zsh"):
            if shutil.which(shell) is None:
                continue
            for review, mode in (("", "normal"), ("--review", "normal"), ("", "moved"), ("", "missing"), ("", "multiroot")):
                with self.subTest(shell=shell, review=review, mode=mode):
                    with tempfile.TemporaryDirectory(dir=fixture) as d:
                        root = Path(d)
                        cwd = root / "repo"
                        shutil.copytree(fixture / "template", cwd)
                        def git(*args):
                            return subprocess.check_output(["git", "-C", str(cwd), *args], text=True, stderr=subprocess.STDOUT).strip()
                        git("commit", "--allow-empty", "-m", "old history #58")
                        base = git("rev-parse", "HEAD")
                        origin = root / "origin.git"
                        git("clone", "--bare", str(cwd), str(origin))
                        git("remote", "add", "origin", str(origin))
                        branch = "idd/chain-42-test"
                        git("checkout", "-b", branch)
                        (cwd / "root.txt").write_text("root")
                        git("add", "root.txt")
                        git("commit", "-m", "implemented #42")
                        root_head = git("rev-parse", "HEAD")
                        (cwd / "partial.txt").write_text("partial")
                        git("add", "partial.txt")
                        git("commit", "-m", "partial #57")
                        head = git("rev-parse", "HEAD")
                        if mode == "moved":
                            # Another actor changes the published ref after reception.
                            hook = origin / "hooks" / "post-receive"
                            hook.write_text(f"#!/bin/sh\ngit update-ref refs/heads/{branch} {base}\n")
                            hook.chmod(0o700)
                        manifest = root / "manifest.json"
                        manifest.write_text(json.dumps({"spawned": [
                            {"issue_number": 57, "spawned_by": "verify", "spawn_step": "1"},
                            {"issue_number": 58, "spawned_by": "verify", "spawn_step": "1"},
                        ]}))
                        stub = root / "plugin" / "scripts"
                        stub.mkdir(parents=True)
                        script = SKILL.parents[2] / "scripts"
                        for fname in ("block-values.py", "issue-ref.py"):
                            shutil.copy2(script / fname, stub / fname)
                        (stub / "lib").mkdir()
                        shutil.copy2(script / "lib" / "issuerefs.py", stub / "lib" / "issuerefs.py")
                        # Fake egress captures what the real Phase 3 sends, never calls GitHub.
                        (stub / "gh-egress.sh").write_text(
                            '#!/bin/bash\nwhile [ "$#" -gt 0 ]; do\n'
                            'if [ "$1" = --body ]; then shift; printf "%s" "$1" > "$CAPTURE"; fi; shift; done\n'
                            'echo https://example.invalid/pull/1\n', encoding="utf8")
                        # Leave the authentic privacy parsing/tracing logic installed.
                        body = root / "body"
                        block_checked = block.replace("SCRUB_LEVEL='<SCRUB>'", "SCRUB_LEVEL='warn'")
                        setup = r"""
set -eu
CWD=$1
CLAUDE_PLUGIN_ROOT=$2
MANIFEST=$3
export CAPTURE=$4
REVIEW_FLAG=$5
DEFAULT=main
CLUSTER_BRANCH=idd/chain-42-test
GITHUB_REPO=fixture/repo
N_ROOTS=1
LOWEST_ROOT=42
ROOT_ISSUES_SORTED=(42)
TRAVERSAL=dfs
declare -A ROOT_ID_MAP PROCESSED
ROOT_ID_MAP[42]=42
ROOT_ID_MAP[57]=42
ROOT_ID_MAP[58]=42
ROOT_ID_MAP[59]=42
ROOT_ID_MAP[60]=42
PROCESSED[42]=verified
PROCESSED[57]=failed
PROCESSED[59]=meeting
PROCESSED[60]=tracker
CHAINED_ORDER=(42)
MEETINGS=(59)
gh() { printf 'Synthetic title\n'; }
"""
                        if mode == "missing":
                            setup += "\nunset 'ROOT_ID_MAP[57]'\n"
                        if mode == "multiroot":
                            setup += "\nROOT_ISSUES_SORTED=(42 57)\nROOT_ID_MAP[57]=57\nN_ROOTS=2\nIFS=$'\\n'\n"
                        p = subprocess.run([shell, "-c", setup + block_checked, "_", str(cwd),
                                            str(stub.parent), str(manifest), str(body), review],
                                           text=True, capture_output=True)
                        if mode == "missing":
                            self.assertNotEqual(p.returncode, 0, p.stdout + p.stderr)
                            self.assertIn("Missing cluster member state", p.stderr)
                            self.assertFalse(body.exists())
                            self.assertEqual(git("ls-remote", "origin", f"refs/heads/{branch}"), "")
                            continue
                        if mode == "moved":
                            self.assertNotEqual(p.returncode, 0, p.stdout + p.stderr)
                            self.assertIn("Published cluster head changed", p.stderr)
                            self.assertFalse(body.exists())  # no second publication or PR creation
                            self.assertEqual(git("rev-parse", branch), head)
                            self.assertEqual(git("rev-parse", "main"), base)
                            self.assertEqual(git("ls-remote", "origin", f"refs/heads/{branch}").split()[0], base)
                            continue
                        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
                        content = body.read_text()
                        self.assertIn(f"{base}..{head}", content)
                        self.assertIn("Review target (unverified)", content)
                        for issue, phase in [(42, "verified"), (57, "failed"), (58, "not-run"), (59, "meeting"), (60, "tracker")]:
                            self.assertIn(f"| #{issue} | {57 if mode == 'multiroot' and issue == 57 else 42} | {phase} |", content)
                        self.assertIn(f"| #42 | 42 | verified | {root_head} |", content)
                        self.assertIn(f"| #57 | {57 if mode == 'multiroot' else 42} | failed | {head} |", content)
                        self.assertEqual(content.splitlines()[0], "Refs #42 #57 ")
                        self.assertIn("| #58 | 42 | not-run | none |", content)
                        # Feed the actual Phase 3 PR body through the production
                        # verifier source boundary. Neither reader invents a PASS.
                        snapshot = root / "review-snapshot"
                        fixture_pr = root / "pr.json"
                        fixture_pr.write_text(json.dumps({"number": 1, "state": "OPEN",
                            "headRefName": branch, "baseRefName": "main", "baseRefOid": base,
                            "headRefOid": head, "body": content}))
                        fakebin = root / "bin"
                        fakebin.mkdir()
                        fakegh = fakebin / "gh"
                        fakegh.write_text("""#!/usr/bin/env python3
import json, os, sys
if sys.argv[1] == "api":
    path = sys.argv[2]
    if path == "repos/fixture/repo":
        result = {"id": 100, "full_name": "fixture/repo", "url": "https://api.github.com/repos/fixture/repo"}
    elif "/comments?" in path:
        result = []
    else:
        n = int(path.rsplit("/", 1)[1])
        result = {"id": 1000+n, "number": n, "title": f"Member {n}", "body": "Requirement",
                  "state": "open", "comments": 0, "updated_at": "2027-01-01T10:00:00Z", "repository_url": "https://api.github.com/repos/fixture/repo"}
    print(json.dumps(result))
else:
    print(open(os.environ["OBSERVATION"]).read())
""")
                        fakegh.chmod(0o700)
                        env = dict(os.environ, PATH=str(fakebin)+":"+os.environ["PATH"],
                                   OBSERVATION=str(fixture_pr))
                        observed = subprocess.run(["python3", "-I", str(script / "chain-review-scope.py"),
                            "freeze", "--directory", str(cwd), "--repo", "fixture/repo", "--pr", "1",
                            "--snapshot", str(snapshot)], capture_output=True, text=True, env=env)
                        self.assertEqual(observed.returncode, 0, observed.stdout+observed.stderr)
                        frozen = json.loads(observed.stdout)
                        self.assertEqual(frozen["code_members"], [42,57,58])
                        self.assertEqual(frozen["noncode_members"], [59,60])
                        self.assertEqual(frozen["held_members"], [57,58])
                        self.assertFalse(frozen["review_pass"])
                        self.assertNotIn("cluster ready to merge", content)
                        self.assertIn("Pending: exact cluster-head review", content)
                        self.assertEqual(git("rev-parse", "main"), base)
                        self.assertEqual(git("ls-remote", "origin", f"refs/heads/{branch}").split()[0], head)

    def test_legacy_chain_without_review_cannot_claim_aggregate_pass(self):
        text = SKILL.read_text()
        block = text.split("# Verify-gated terminal disposition", 1)[1].split("\ncat <<EOF", 1)[0]
        block = "# Verify-gated terminal disposition" + block
        script = r"""
set -eu
PR_URL=https://example.invalid/pull/1
REVIEW_FLAG=""
REFS_LIST="#42 #57"
declare -A FAIL_ROOTS=()
""" + block + r"""
printf '%s\n%s\n' "$VERIFY_LINE" "$NEXT_STEPS"
"""
        out = subprocess.run(["bash", "-c", script], text=True, capture_output=True)
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn("pending exact cluster-head review", out.stdout)
        self.assertNotIn("PASS across cluster", out.stdout)
        self.assertNotIn("Merge https://", out.stdout)

    def test_depth_limit(self):
        out = self.run_block([spawn(51)], depth=3)
        self.assertIn("QUEUE=50\n", out)


if __name__ == "__main__":
    unittest.main(verbosity=2)
