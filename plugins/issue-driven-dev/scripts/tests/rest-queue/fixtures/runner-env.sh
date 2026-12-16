# Not a suite: one block that writes down what it was given, for run_parallel.py's own checks in ../test.sh (#593).
# RUNNER_MARKS is a folder the caller made.
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/../../../lib/assert-helpers.sh"
# ── block: given ──
printf '%s|%s|%s|%s' "${LC_CTYPE-unset}" "${PYTHONCOERCECLOCALE-unset}" "${IDD_RQ_COERCE-unset}" "${IDD_RQ_ROW-unset}" > "$RUNNER_MARKS/given"
assert_eq "env: the block that writes down what it was given" 1 1
