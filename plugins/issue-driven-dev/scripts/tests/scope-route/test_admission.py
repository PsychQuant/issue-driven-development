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
            for flag, failed in (("--review", False), ("", True)):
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

    def test_depth_limit(self):
        out = self.run_block([spawn(51)], depth=3)
        self.assertIn("QUEUE=50\n", out)


if __name__ == "__main__":
    unittest.main(verbosity=2)
