#!/usr/bin/env bash
# close-retroactive-table — the table of `idd-close --retroactive` names every step (#521).
#
# The mode is described by a table: one row per step of the normal close, with
# what the mode does there. Five steps had no row (1.55, 3.5, 3.6, 6.3, 6.8), and
# the sentence above the table could be read as "a step without a row runs as
# usual" or as "only the listed steps run". The table is now closed: every
# `### Step` heading of the skill has exactly one row, and a new step without a
# row fails here.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL="$HERE/../../../skills/idd-close/SKILL.md"
. "$HERE/../../lib/assert-helpers.sh"

WORK="$(mktemp -d)" || exit 1
trap 'rm -rf "$WORK"' EXIT

echo "close-retroactive-table: every step has a row"

# The table: the rows between the mode's heading and the next heading whose first cell names a step.
awk '/^## Retroactive remediation mode/{f=1; next} f && /^#{2,3} /{exit} f && /^\| \*{0,2}Step /{print}' "$SKILL" > "$WORK/rows.txt"
require "the retroactive table has rows" test -s "$WORK/rows.txt"

# Step numbers named in the first cell of each row ("Step 0 / 1.5 / 1.57 gates" names three).
python3 -I - "$WORK/rows.txt" > "$WORK/table-steps.txt" <<'PY'
import re, sys
for row in open(sys.argv[1], encoding="utf-8"):
    cell = row.split("|")[1]
    for n in re.findall(r"(?<![0-9.])[0-9]+(?:\.[0-9]+)?(?![0-9.])", cell):
        print(n)
PY
# Step numbers that are headings of the skill.
sed -n 's/^### Step \([0-9][0-9.]*\):.*/\1/p' "$SKILL" > "$WORK/skill-steps.txt"
require "the skill has step headings" test -s "$WORK/skill-steps.txt"

# spec-example: idd-close-retroactive / what each step does in the retroactive mode
MISSING=""; TWICE=""
while IFS= read -r n; do
  c=$(grep -cx -- "$n" "$WORK/table-steps.txt" || true)
  [ "$c" -ge 1 ] || MISSING="$MISSING $n"
  [ "$c" -le 1 ] || TWICE="$TWICE $n"
done < "$WORK/skill-steps.txt"
assert_eq "every '### Step' heading of the skill has a row in the retroactive table" "" "$MISSING"
assert_eq "no step has two rows" "" "$TWICE"
UNKNOWN=""
while IFS= read -r n; do
  grep -qx -- "$n" "$WORK/skill-steps.txt" || UNKNOWN="$UNKNOWN $n"
done < "$WORK/table-steps.txt"
assert_eq "the table names no step the skill does not have" "" "$UNKNOWN"

# what the five steps of #521 do, as the table says it
row_of() { python3 -I - "$WORK/rows.txt" "$1" <<'PY'
import re, sys
for row in open(sys.argv[1], encoding="utf-8"):
    cells = row.split("|")
    if sys.argv[2] in re.findall(r"(?<![0-9.])[0-9]+(?:\.[0-9]+)?(?![0-9.])", cells[1]):
        print(cells[2].strip())
PY
}
assert_grep "Step 1.55 (merge-completeness) is skipped with the other gates" "跳過" "$(row_of 1.55)"
assert_grep "Step 3.5 (follow-up keywords) runs" "照常" "$(row_of 3.5)"
assert_grep "Step 3.6 (residue) runs" "照常" "$(row_of 3.6)"
assert_grep "Step 6.3 (doc-sync) is skipped" "跳過" "$(row_of 6.3)"
assert_grep "Step 6.8 (tree lock release) runs" "照常" "$(row_of 6.8)"
# every row says one of the words the table uses for "what happens"
BAD=$(python3 -I - "$WORK/rows.txt" <<'PY'
import sys
for row in open(sys.argv[1], encoding="utf-8"):
    cells = row.split("|")
    if not any(w in cells[2] for w in ("跳過", "照常", "reuse", "取代", "強制", "publish")):
        print(cells[1].strip())
PY
)
assert_eq "every row says what the mode does at that step" "" "$BAD"

# the sentence above the table no longer leaves it to the reader
assert_grep "the text says the table is closed" "沒有列到的步驟不存在" "$(cat "$SKILL")"

print_summary close-retroactive-table
