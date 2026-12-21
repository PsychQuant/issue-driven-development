#!/usr/bin/env bash
# Test: a commit lookup for issue N finds the commits that reference #N, and no others (#348).
#
# `git log --grep="#$NUMBER"` is a substring match: `#10` found `#107`, `#100`, `x#100` and `owner/repo#10`, so a
# Current Status listed another issue's commit, the verify diff range took in other commits, and the semantic gate of
# idd-close was satisfied by another issue's commit. Every lookup now takes its pattern from scripts/issue-ref.py, the
# git form of the rule in scripts/lib/issuerefs.py (references/pr-issue-matching.md), and runs `git log -E --grep`.
#
# Checks: (a) the pattern against a throwaway repository's commits; (b) --then; (c) what the script refuses;
# (d) close-final-state.py reads the pattern as an extended expression; (e) no skill, reference, rule or script
# runs an unbounded `--grep` on `#<number>` (one named exception); (f) the PR↔issue check of idd-verify compares
# whole lines.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
REF="$PLUGIN/scripts/issue-ref.py"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup

R="$(git_fixture_mktemp)" || exit 1
WD="$(git_fixture_mktemp)" || exit 1
WORK_OUT="$WD/out"
git_fixture_init "$R" -b main
git -C "$R" config user.email t@t.t
git -C "$R" config user.name t
commit() { git -C "$R" commit -q --allow-empty -m "$1"; }
commit "fix: the parser (#10)"
commit "Refs #10 in a subject"
commit "#10 at the start"
commit "ends with #10."
commit $'feat: several lines\n\nfirst line\nRefs #10\nlast line'
commit "bestASR #107 unrelated"
commit "x#100 glued"
commit "cross-repo PsychQuant/other#10 mention"
commit "another repo#10 mention"
commit "a different issue #1000"
commit "only #1"
commit "feat: a scope (#5 scope 2)"
commit "feat: another (#55 scope 2)"
found() { # $1 = issue number, [$2 = --then text] → the subjects git finds, sorted
  local re
  if [ $# -ge 2 ]; then re="$(python3 -I "$REF" --then "$2" "$1")" || return 1
  else re="$(python3 -I "$REF" "$1")" || return 1; fi
  git -C "$R" log -E --grep="$re" --format=%s | LC_ALL=C sort
}

# ── (a) the bounded rule ────────────────────────────────────────────────────
# spec-example: idd-existing-work-lookup / which commits reference issue 10
GOT="$(found 10)"
for s in "fix: the parser (#10)" "Refs #10 in a subject" "#10 at the start" "ends with #10." "feat: several lines"; do
  assert_grep "#10 finds: $s" "$s" "$GOT"
done
for s in "bestASR #107 unrelated" "x#100 glued" "cross-repo PsychQuant/other#10 mention" "another repo#10 mention" "a different issue #1000"; do
  refute_grep "#10 does not find: $s" "$s" "$GOT"
done
assert_eq "#10 finds exactly five commits" 5 "$(printf '%s\n' "$GOT" | grep -c .)"
assert_eq "#1 finds only the commit that names #1" "only #1" "$(found 1)"
assert_eq "the old substring lookup found more (control)" 10 "$(git -C "$R" log --grep="#10" --format=%s | grep -c .)"

# ── (b) --then: a literal after the number ──────────────────────────────────
assert_eq "--then ' scope' finds #5 scope, not #55 scope" "feat: a scope (#5 scope 2)" "$(found 5 " scope")"
python3 -I "$REF" --then "1x" 5 > "$WORK_OUT" 2>/dev/null; RC=$?
assert_eq "--then that starts with a digit is refused (it would extend the number)" 2 "$RC"

# ── (c) what is not an issue number ─────────────────────────────────────────
for bad in "" 0 07 abc 1e3 -5 1234567890 "10 11"; do
  python3 -I "$REF" "$bad" > "$WORK_OUT" 2>/dev/null; RC=$?
  assert_eq "not an issue number '$bad': exit 2" 2 "$RC"
  assert_eq "… and nothing on stdout (an empty --grep would match every commit)" "" "$(cat "$WORK_OUT")"
done
python3 -I "$REF" > "$WORK_OUT" 2>/dev/null; assert_eq "no argument: exit 2" 2 $?

# ── (d) close-final-state.py takes the pattern as an extended expression ─────
OUT="$(python3 -I "$PLUGIN/scripts/close-final-state.py" --grep "$(python3 -I "$REF" 10)" --cwd "$R" 2>&1)"; RC=$?
assert_eq "close-final-state.py runs with the bounded pattern" 0 "$RC"
assert_true "close-final-state.py passes -E to git log" "grep -qE '\"-E\"|-E' '$PLUGIN/scripts/close-final-state.py'"

# ── (e) no unbounded lookup left ─────────────────────────────────────────────
# A line that runs `--grep` with `#` followed by a shell or Python value (#$N, #${N}, #{n}) and does not take its
# pattern from issue-ref.py. One exception, by name: scripts/marketplace-members.py keeps the wider lookup on purpose
# (more commits can only add touched plugins, so the narrowing stays on the safe side; references/distribution-detection.md).
HITS="$(cd "$PLUGIN" && grep -rnE -- '--grep[= ]+"?#(\$|\{)' skills references rules scripts 2>/dev/null \
  | grep -v '/tests/' | grep -v '^scripts/marketplace-members.py:' || true)"
assert_eq "no unbounded --grep on #<number> in skills, references, rules or scripts" "" "$HITS"
assert_grep "the exception is still the only one (control: it is found)" "marketplace-members.py" \
  "$(cd "$PLUGIN" && grep -rnE -- '--grep[= ]+"?#(\$|\{)' scripts 2>/dev/null)"
for f in skills/idd-update/SKILL.md skills/idd-close/SKILL.md skills/idd-issue/SKILL.md skills/idd-verify/SKILL.md \
         skills/idd-all-chain/SKILL.md skills/idd-report/SKILL.md skills/idd-reorganize/SKILL.md; do
  assert_grep "$f takes its pattern from issue-ref.py" "scripts/issue-ref.py" "$(cat "$PLUGIN/$f")"
done

# ── (f) idd-verify's PR↔issue check compares whole lines ─────────────────────
V="$(cat "$PLUGIN/skills/idd-verify/SKILL.md")"
refute_grep "idd-verify: no substring check of #ISSUE against the PR's refs" 'grep -q "#$ISSUE"' "$V"
assert_grep "idd-verify: a whole-line check instead" 'grep -qx "#$ISSUE"' "$V"
assert_true "a whole-line check does not take #107 for #10" '! printf "#107\n" | grep -qx "#10"'
assert_true "… and takes #10" 'printf "#10\n" | grep -qx "#10"'

print_summary "commit-issue-ref"
