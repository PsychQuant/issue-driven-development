#!/usr/bin/env bash
# test.sh — drift-guard for the #228 idd-verify diff-freshness gate.
#
# #228 (from cluster-verify DA-CRIT-1, 2026-07-06 live incident): idd-verify
# freezes the diff to /tmp at Step 1; if the branch gets another commit while
# the ensemble is reviewing, the frozen diff silently diverges from shipping
# HEAD and an aggregate PASS gets transferred onto code nobody reviewed.
# The gate: record FROZEN_SHA at freeze time, compare before merge/aggregate,
# mismatch → refuse aggregate + require re-freeze / delta round. Plus the
# discipline sentence: the orchestrator must not commit mid-verify (fixes
# accumulate to round end — the DA-CRIT-1 handling, now normative).
#
# WHY A CONTENT DRIFT-GUARD: idd-verify is prose (an AI prompt); the
# falsifiable equivalent is asserting the SKILL encodes the gate mechanism.
# Needles are distinctive to #228 (0-occurrence before the change).
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
VERIFY="$PLUGIN_ROOT/skills/idd-verify/SKILL.md"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"

assert_file_exists "idd-verify SKILL.md exists" "$VERIFY"

# ── freeze-time: HEAD sha recorded alongside the frozen diff ──
assert_output_grep "freeze records FROZEN_SHA"                    "FROZEN_SHA"        "$VERIFY"
assert_output_grep "get_diff bootstrap task mentions frozen sha"  "記 FROZEN_SHA"      "$VERIFY"

# ── gate: bootstrap task exists + runs BEFORE merge/aggregate ──
assert_output_grep "freshness_gate bootstrap step exists"         "freshness_gate"    "$VERIFY"
assert_output_grep "gate is a named Step (diff-freshness)"        "Diff-freshness gate" "$VERIFY"

# ── mismatch behavior: refuse aggregate, require re-freeze (option a) ──
assert_output_grep "mismatch refuses the aggregate"               "拒絕 aggregate"     "$VERIFY"
assert_output_grep "remedy is re-freeze + delta review"           "re-freeze"         "$VERIFY"

# ── discipline sentence: no mid-verify commits by the orchestrator ──
assert_output_grep "in-flight no-commit discipline present"       "verify in-flight 期間不得 commit" "$VERIFY"
assert_output_grep "fixes accumulate to round end"                "累積到 round 結束"   "$VERIFY"

# ── provenance: the gate cites its motivating incident ──
assert_output_grep "gate cites DA-CRIT-1 incident (#228)"         "DA-CRIT-1"         "$VERIFY"

# ── the gate reads the reviewed branch again, not what happens to be checked out (#887 review) ──
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
R="$(git_fixture_mktemp)" || exit 1
awk '/^# >>> freshness-gate/{f=1;next} /^# <<< freshness-gate/{f=0} f' "$VERIFY" > "$R/../gate-$$.sh"; GATE="$R/../gate-$$.sh"
require "the gate's block was found in the skill" test -s "$GATE"
git_fixture_init "$R" -b main; echo a > "$R/a"; git -C "$R" add a; git -C "$R" commit -qm a
git -C "$R" checkout -q -b topic; echo b > "$R/a"; git -C "$R" commit -qam b; FROZEN=$(git -C "$R" rev-parse HEAD); git -C "$R" checkout -q main
# the block carries every value it reads: another shell has none of them (#887). Run as written, or with a word that is no
# source, it stops
# spec-example: idd-verify / what the freshness gate compares
fill() { sed -e "s|^INPUT_SOURCE='[^']*'|INPUT_SOURCE='$1'|" -e "s|FROZEN_SHA='[^']*'|FROZEN_SHA='$3'|" -e "s|^PR='[^']*'|PR='9'|" -e "s|GITHUB_REPO='[^']*'|GITHUB_REPO='o/r'|" \
  -e "s|BRANCH='[^']*'|BRANCH='$2'|" "$GATE" > "$GATE.run"; }
gate() { fill "$@"; OUT="$(cd "$R" && env -u PR -u GITHUB_REPO -u BRANCH bash "$GATE.run" 2>&1)"; RC=$?; }   # source, branch, FROZEN_SHA
stops() { OUT="$(cd "$R" && env -u PR -u GITHUB_REPO -u BRANCH bash "$1" 2>&1)"; assert_exit "$2: it stops" 1 $?; assert_grep "… and says that nothing was compared" "nothing was compared" "$OUT"; refute_grep "… not that something moved" "拒絕 aggregate" "$OUT"; }
stops "$GATE" "run as written, no value filled in"
HERE_SHA=$(git -C "$R" rev-parse HEAD)
for bad in "" commits "pr|branch|local"; do sed -e "s/^INPUT_SOURCE='[^']*'/INPUT_SOURCE='$bad'/" -e "s/FROZEN_SHA='[^']*'/FROZEN_SHA='$HERE_SHA'/" "$GATE" > "$GATE.run"; stops "$GATE.run" "INPUT_SOURCE [$bad]"; done
for bad in "" "<FROZEN_SHA>"; do fill branch topic "$bad"; stops "$GATE.run" "FROZEN_SHA [$bad]"; done
gh() { case "$*" in "pr view 9 --repo o/r --json headRefOid"*) printf '%s\n' "$PR_HEAD"; [ -n "$PR_HEAD" ] ;; *) return 1 ;; esac; }; export -f gh; export PR_HEAD
PR_HEAD="$FROZEN"; gate pr "" "$FROZEN"; assert_eq "a pull request whose head is the one reviewed, another commit is checked out" "0|" "$RC|$OUT"
PR_HEAD=0123456789012345678901234567890123456789; gate pr "" "$HERE_SHA"; assert_grep "a pull request that got a commit, the reviewed one is checked out" "拒絕 aggregate" "$OUT"
assert_exit "… and the block fails" 1 "$RC"
PR_HEAD=; fill pr "" "$FROZEN"; stops "$GATE.run" "a pull request whose head cannot be read"
for name in PR GITHUB_REPO; do PR_HEAD="$FROZEN"; fill pr "" "$FROZEN"; sed "s|$name='[^']*'|$name='<$name>'|" "$GATE.run" > "$GATE.r2"; mv "$GATE.r2" "$GATE.run"; stops "$GATE.run" "a pull request, $name not filled in"; done
gate branch topic "$FROZEN"; assert_eq "--branch, another branch is checked out: nothing moved" "0|" "$RC|$OUT"
gate local "" "$HERE_SHA"; assert_eq "a local range: HEAD" "0|" "$RC|$OUT"
git -C "$R" checkout -q topic; echo c > "$R/a"; git -C "$R" commit -qam c; git -C "$R" checkout -q main
gate branch topic "$FROZEN"; assert_grep "the reviewed branch got a commit: refused" "拒絕 aggregate" "$OUT"; assert_exit "… and the block fails" 1 "$RC"
for step in BASE_SHA FROZEN_SHA spec-block.md history shape rules lens-prompt codex-prompt; do assert_grep "… and the re-freeze names $step" "$step" "$OUT"; done
fill branch gone "$FROZEN"; stops "$GATE.run" "a branch that is gone"
# what is compared is said the same way everywhere (#887)
refute_output_grep "the todo of the gate does not say HEAD for every source" "vs 當前 HEAD" "$VERIFY"
assert_output_grep "the table of the profiles names the branch" "\`--branch\` 比那條 branch 的 head" "$PLUGIN_ROOT/references/verify-profiles.md"
rm -f "$GATE" "$GATE.run"

print_summary "verify-diff-freshness (#228)"
