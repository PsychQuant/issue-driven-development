# Not a suite: blocks run_parallel.py must count as failed, for its own checks in ../test.sh (#593). The lines
# of rows are written by hand here, so that a block can answer wrongly.
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/../../../lib/assert-helpers.sh"
# ── block: good (rows) ──
n=0; ran=0
for name in a b; do n=$((n + 1)); [ "${IDD_RQ_ROW:-}" = "$n" ] || continue; ran=$((ran + 1)); assert_eq "rows: row $name of the good table" 1 1; done
echo "idd-rq-rows: $ran of $n"
# ── block: check-outside (rows) ──
assert_eq "rows: a check outside the rows of a table" 1 1
n=0; ran=0
for name in a b; do n=$((n + 1)); [ "${IDD_RQ_ROW:-}" = "$n" ] || continue; ran=$((ran + 1)); assert_eq "rows: row $name of the table with a check outside" 1 1; done
echo "idd-rq-rows: $ran of $n"
# ── block: every-row (rows) ──
if [ "${IDD_RQ_ROW:-}" = 0 ]; then echo "idd-rq-rows: 0 of 2"; else
  for name in a b; do assert_eq "rows: row $name of the table that runs every row in each process" 1 1; done
  echo "idd-rq-rows: 2 of 2"
fi
# ── block: no-line (rows) ──
assert_eq "rows: a block marked as rows that prints no line of rows" 1 1
# ── block: nothing ──
echo "a block with no check"
