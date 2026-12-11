# Not a suite: a file run_parallel.py runs with no failure, for its own checks in ../test.sh (#593): two blocks,
# a table of three rows, and a block that runs alone at the end. RUNNER_MARKS is a folder the caller made; every
# process leaves a file there, and the last block reads what the others left.
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/../../../lib/assert-helpers.sh"
ROW_AT=0; ROWS_RAN=0
this_row() { ROW_AT=$((ROW_AT + 1)); [ -z "${IDD_RQ_ROW:-}" ] || [ "$IDD_RQ_ROW" = "$ROW_AT" ] || return 1; ROWS_RAN=$((ROWS_RAN + 1)); }
rows_end() { [ -z "${IDD_RQ_ROW:-}" ] || printf 'idd-rq-rows: %s of %s\n' "$ROWS_RAN" "$ROW_AT"; ROW_AT=0; ROWS_RAN=0; }
# ── block: first ──
assert_eq "passes: the first block" 1 1
: > "$RUNNER_MARKS/first"
# ── block: table (rows) ──
for name in a b c; do
  this_row || continue
  assert_eq "passes: row $name runs in a process that was given its number" "$ROW_AT" "${IDD_RQ_ROW:-none}"
  : > "$RUNNER_MARKS/row-$name.$$"
done
rows_end
# ── block: alone (serial) ──
assert_eq "passes: the block that runs alone starts after the other blocks and the three rows ended, each row in a process of its own" \
  "first row-a row-b row-c second" "$(ls "$RUNNER_MARKS" | sed 's/\.[0-9]*$//' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
assert_eq "passes: and the three rows ran in three processes" "3" "$(ls "$RUNNER_MARKS" | sed -n 's/^row-.*\.//p' | LC_ALL=C sort -u | grep -c .)"
# ── block: second ──
sleep 1
assert_eq "passes: the second block" 1 1
: > "$RUNNER_MARKS/second"
