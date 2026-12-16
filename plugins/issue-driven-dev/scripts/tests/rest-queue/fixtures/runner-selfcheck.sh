# Not a suite: five blocks for run_parallel.py's own checks in ../test.sh (#593). One passes, one ends before
# its summary with exit 0, one has a failing check, one exits 3 after its summary, and one reads a variable that
# only the first block set, inside $( ), where set -u ends the $( ) and not the block.
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/../../../lib/assert-helpers.sh"
# ── block: passes ──
SET_BY_THE_FIRST_BLOCK=1
assert_eq "selfcheck: a check that passes" 1 1
# ── block: ends-early ──
assert_eq "selfcheck: a check before the block ends early" 1 1
exit 0
assert_eq "selfcheck: a check the block never reaches" 1 1
# ── block: fails ──
assert_eq "selfcheck: a check that fails" 1 2
# ── block: exits-three ──
trap 'exit 3' EXIT
assert_eq "selfcheck: a check in a block whose shell exits 3 after its summary" 1 1
# ── block: reads-unset ──
got=$(printf '%s' "$SET_BY_THE_FIRST_BLOCK")
assert_eq "selfcheck: a check that holds because the variable of another block is not set here" "" "$got"
