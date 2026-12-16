# Not a suite: a file run_parallel.py runs with no failure, for its own checks in ../test.sh (#593): two blocks,
# a table of three rows (its line of rows written by hand), and a block that runs alone at the end. RUNNER_MARKS
# is a folder the caller made; every process leaves a file there, and the last block reads what the others left.
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/../../../lib/assert-helpers.sh"
# ── block: first ──
assert_eq "passes: the first block" 1 1
: > "$RUNNER_MARKS/first"
# ── block: table (rows) ──
n=0; ran=0
for name in a b c; do
  n=$((n + 1)); [ "${IDD_RQ_ROW:-}" = "$n" ] || continue; ran=$((ran + 1))
  assert_eq "passes: row $name" 1 1
  : > "$RUNNER_MARKS/row-$name.$$"
done
echo "idd-rq-rows: $ran of $n"
# ── block: alone (serial) ──
assert_eq "passes: the block that runs alone starts after the other blocks and the three rows ended, each row in a process of its own" \
  "first row-a row-b row-c second" "$(ls "$RUNNER_MARKS" | sed 's/\.[0-9]*$//' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
assert_eq "passes: and the three rows ran in three processes" "3" "$(ls "$RUNNER_MARKS" | sed -n 's/^row-.*\.//p' | LC_ALL=C sort -u | grep -c .)"
# ── block: second ──
sleep 1
assert_eq "passes: the second block" 1 1
: > "$RUNNER_MARKS/second"
