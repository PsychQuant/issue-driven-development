# Not a suite: a block line run_parallel.py does not read, for its own checks in ../test.sh (#593).
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/../../../lib/assert-helpers.sh"
# ── block: fine ──
assert_eq "badline: a check in a block that is marked well" 1 1
# ── block: Two Words ──
assert_eq "badline: a check under a block line the runner does not read" 1 1
