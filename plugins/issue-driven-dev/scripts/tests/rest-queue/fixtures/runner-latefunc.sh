# Not a suite: a function defined after the first block line, for run_parallel.py's own checks in ../test.sh (#593).
# The second block would call it, and no block gets what another block defines.
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/../../../lib/assert-helpers.sh"
# ── block: one ──
late_helper() { echo "from the first block"; }
assert_eq "latefunc: the block that defines the function" "from the first block" "$(late_helper)"
# ── block: two ──
late_helper > /dev/null 2>&1
assert_eq "latefunc: a check after a call that found no such function" 1 1
