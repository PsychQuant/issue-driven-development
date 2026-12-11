# Not a suite: three blocks for run_parallel.py's own checks in ../test.sh (#593). One passes, one ends before
# its summary with exit 0, one has a failing check.
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/../../../lib/assert-helpers.sh"
# ── block: passes ──
assert_eq "selfcheck: a check that passes" 1 1
# ── block: ends-early ──
assert_eq "selfcheck: a check before the block ends early" 1 1
exit 0
assert_eq "selfcheck: a check the block never reaches" 1 1
# ── block: fails ──
assert_eq "selfcheck: a check that fails" 1 2
