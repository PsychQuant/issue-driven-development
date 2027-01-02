#!/usr/bin/env bash
# Test: a rejected plan leaves the issue at `diagnosed` (#500).
#
# idd-plan wrote `needs-fix` when the user rejected the plan. idd-list and idd-update read `needs-fix`
# as "verify failed", so the list sent the user to diagnose a verify failure that never happened.
# Decision 2026-12-21: a rejected plan is no plan, the phase stays `diagnosed`. The phase is read from
# the heading of the last comment, so the abort comment has a heading of its own and the two readers
# know it. Three files have to agree; this suite reads the three.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
PLAN="$PLUGIN/skills/idd-plan/SKILL.md"
UPDATE="$PLUGIN/skills/idd-update/SKILL.md"
LIST="$PLUGIN/skills/idd-list/SKILL.md"

lines_with() { grep -F -- "$2" "$1" || true; }   # file, text → the lines that hold it

echo "idd-plan"
# Every line of idd-plan that names needs-fix says the phase is NOT set to it.
BAD=$(lines_with "$PLAN" 'needs-fix' | grep -v -e '不改成' || true)
assert_eq "no line of idd-plan sets the phase to needs-fix" "" "$BAD"
ABORT=$(lines_with "$PLAN" '| Aborted |')
assert_eq "the Aborted row is there, once" 1 "$(printf '%s\n' "$ABORT" | grep -c . )"
assert_grep "the Aborted row keeps the phase at diagnosed" '留在 `diagnosed`' "$ABORT"
assert_grep "the Aborted row gives the abort comment its heading" '## Plan Aborted' "$ABORT"
# The comment is posted first: a synchronisation that runs before it sees the plan and writes `planning`.
ORDER=$(printf '%s' "$ABORT" | python3 -I -c 'import sys
s = sys.stdin.read(); a, b = s.find("## Plan Aborted"), s.find("/idd-update #NNN")
print("comment-first" if 0 <= a < b else "wrong")')
assert_eq "the Aborted row posts the comment before it runs idd-update" "comment-first" "$ORDER"
assert_grep "...and says what to do while plan mode still refuses writes" 'plan mode' "$ABORT"
assert_grep "the task line of Step 5 says the same" 'Aborted → phase 留在 diagnosed' "$(cat "$PLAN")"

DOC=$(lines_with "$PLUGIN/../../docs/commands.md" '`EnterPlanMode` review')
assert_grep "docs/commands.md: stopping a plan leaves the phase at diagnosed" 'phase stays `diagnosed`' "$DOC"
refute_grep "docs/commands.md: ...and does not name needs-fix" 'needs-fix' "$DOC"

# spec-example: actionability-gate / phase by the last comment
echo "the two readers"
ROW=$(lines_with "$UPDATE" 'Plan Aborted' | grep -F '|' | head -1)
assert_grep "idd-update: a Plan Aborted comment is the phase diagnosed" '`diagnosed`' "$ROW"
refute_grep "idd-update: ...and that row does not name needs-fix" 'needs-fix' "$ROW"
assert_grep "idd-update: the heading is in the list of headings it scans" '`## Plan Aborted`' "$(cat "$UPDATE")"
assert_grep "idd-list: the same heading, the same phase" '`## Plan Aborted` → `diagnosed`' "$(cat "$LIST")"
assert_grep "idd-update: needs-fix is still what a failed verify gives" '| Verify (FAIL / findings) | `needs-fix` |' "$(cat "$UPDATE")"
assert_grep "idd-list: needs-fix is still a failed verify" '`needs-fix` — verify 失敗' "$(cat "$LIST")"

print_summary "plan-abort-phase (#500)"
exit $?
