# Not a suite: a file for run_parallel.py's own checks in ../test.sh (#593). The runner names one folder for the run
# in IDD_RQ_AUDIT_DIR. Two blocks and the two rows of a table leave a log there, one block leaves none, and the last
# block, which runs alone after the others, reads what they left: a check over the whole run sees every block.
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/../../../lib/assert-helpers.sh"
leave() { printf 'OK %s\n' "$IDD_RQ_BLOCK" > "$IDD_RQ_AUDIT_DIR/$IDD_RQ_BLOCK${IDD_RQ_ROW:+.row-$IDD_RQ_ROW}.log"; }
# ── block: one ──
leave
assert_eq "logs: the first block" 1 1
# ── block: table (rows) ──
leave
n=0; ran=0
for name in a b; do
  n=$((n + 1)); [ "${IDD_RQ_ROW:-}" = "$n" ] || continue; ran=$((ran + 1))
  assert_eq "logs: row $name" 1 1
done
echo "idd-rq-rows: $ran of $n"
# ── block: leaves-none ──
assert_eq "logs: the block that leaves no log" 1 1
# ── block: reads-them (serial) ──
leave
assert_eq "logs: the block that runs last reads the lines of every block before it, and its own" \
  "OK one|OK reads-them|OK table|OK table|OK table" "$(cat "$IDD_RQ_AUDIT_DIR"/*.log | LC_ALL=C sort | tr '\n' '|' | sed 's/|$//')"
