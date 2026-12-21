#!/usr/bin/env bash
# Test: the `### Clarity Surface` readers find the block's end and its rows
# without depending on what a model wrote in the Type cell (#343, #322 defect 2).
#
# WHY THIS EXISTS
#
# Two readers of the same block, two defects:
#
# - `/idd-clarify --status resolved=<idx>,…` (Step 5b) located row <idx> as the
#   idx-th line whose Type cell BEGAN WITH one of the four lowercase enum
#   literals. The Type cell is model-written. PsychQuant/parallel-ai-agents#48
#   had `| **Terminology — 未定義的識別碼** | …` — no row matched, so every
#   index was "out of range" and the skill's only resolve path was closed (#343).
#
# - Both `/idd-clarify` Step 5b and `/idd-diagnose` Step 0.5 cut the block with
#   an awk that stops at the next `### `. `## Current Status` usually follows
#   the block, and two hashes did not stop it: the "block" ran on into the next
#   section, where a table cell reading `surfaced` counts as an unresolved
#   clarity row and refuses a clean diagnose (#322 defect 2).
#
# This suite cuts the idd-clarify statements out of the skill as written and runs
# them on fixture bodies. `/idd-diagnose` Step 0.5 reads the block through
# scripts/clarity-gate.py since #322; its cases here call that reader (the
# reader's own cases are in scripts/tests/clarity-gate).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

CLARIFY="$PLUGIN/skills/idd-clarify/SKILL.md"
DIAGNOSE="$PLUGIN/skills/idd-diagnose/SKILL.md"
TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# The two BLOCK statements are one line each. ROW_LINES runs from its first
# line to the line that closes its awk program: `')` alone on a line.
grep -m1 '^BLOCK=\$(echo "\$BODY"' "$CLARIFY" > "$TMP/clarify-block.sh"
awk '
  /^ROW_LINES=\$\(echo "\$BLOCK"/ { on = 1 }
  on { print; if ($0 ~ /^\047\)[[:space:]]*$/) exit }
' "$CLARIFY" > "$TMP/clarify-row.sh"
require "idd-clarify: the BLOCK statement was found" test -s "$TMP/clarify-block.sh"
require "idd-clarify: the ROW_LINES statement was found" test -s "$TMP/clarify-row.sh"
require "idd-diagnose: Step 0.5 calls the reader" grep -q 'scripts/clarity-gate.py" --issue "$NUMBER"' "$DIAGNOSE"

# What was cut out is RUN below. If the skill's wording changes so that the cut
# no longer ends where the statement does, it would run on into the rest of the
# skill file — prose and other commands. Refuse to execute anything unless each
# piece is exactly the statement it is meant to be.
SAFE=1
[ "$(wc -l < "$TMP/clarify-block.sh")" -eq 1 ] || SAFE=0
[ "$(wc -l < "$TMP/clarify-row.sh")" -le 12 ] && [ "$(tail -n 1 "$TMP/clarify-row.sh")" = "')" ] || SAFE=0
grep -q "| awk " "$TMP/clarify-row.sh" || SAFE=0
if grep -qE '(^|[^[:alnum:]_])(gh|git|rm|curl|eval)([^[:alnum:]_]|$)' "$TMP"/clarify-block.sh "$TMP"/clarify-row.sh; then SAFE=0; fi
assert_eq "the cut-out statements are exactly the two statements (safe to run)" "1" "$SAFE"
if [ "$SAFE" != 1 ]; then
  echo "  not running the statements: the cut does not match the expected shape" >&2
  print_summary
  exit 1
fi
refute_output_grep "idd-clarify: the row lookup does not match on Type literals" "terminology|ambiguity" "$TMP/clarify-row.sh"


row_of() { # body idx -> the row line
  BODY="$1" STATUS_ROW_IDX="$2" bash -c "$(cat "$TMP/clarify-block.sh" "$TMP/clarify-row.sh")"'
printf "%s" "$ROW_LINES"'
}
clarify_block() { BODY="$1" bash -c "$(cat "$TMP/clarify-block.sh")"'; printf "%s" "$BLOCK"'; }
diagnose_surfaced() { # body -> the SURFACED count of the Step 0.5 reader
  printf '%s\n' "$1" | python3 -I "$PLUGIN/scripts/clarity-gate.py" --issue 1 2>/dev/null | sed -n 's/.* SURFACED=\([0-9]*\) .*/\1/p'
}

HEAD='## Problem

text

### Clarity Surface(idd-clarify run 2026-09-08T08:00:00Z)

| Type | Source | Question for you | Status |
|---|---|---|---|'
TAIL='

---

## Current Status

**Phase**: created

| Task | State |
|---|---|
| look at what surfaced | surfaced |

### Key Decisions
- none'

echo "A. canonical rows"
CANON="$HEAD
| terminology | \"a\" | which one? | surfaced |
| ambiguity | \"b\" | both? | resolved @ 2026-09-08T09:00:00Z |
| missing-context | \"c\" | where? | surfaced |$TAIL"
assert_eq "A1 row 1" '| terminology | "a" | which one? | surfaced |' "$(row_of "$CANON" 1)"
assert_eq "A2 row 2" '| ambiguity | "b" | both? | resolved @ 2026-09-08T09:00:00Z |' "$(row_of "$CANON" 2)"
assert_eq "A3 row 3" '| missing-context | "c" | where? | surfaced |' "$(row_of "$CANON" 3)"
assert_eq "A4 row 4 is out of range (empty)" "" "$(row_of "$CANON" 4)"
assert_eq "A5 row 0 is out of range (empty)" "" "$(row_of "$CANON" 0)"

echo "B. the rows of #343 — bold, capitalised, suffixed, and a type outside the enum"
DRIFT="$HEAD
| **Terminology — 未定義的識別碼** | \"x\" | 指哪一個？ | open |
| **Missing context — 變更層級** | \"y\" | 哪一層？ | open |
| **Ambiguity — 「medium fast」拆成兩件事** | \"z\" | 兩件都要？ | open |
| **Unstated rationale — 降 effort 的取捨** | \"w\" | 為什麼？ | open |$TAIL"
assert_grep "B1 row 1 is addressable" "Terminology — 未定義的識別碼" "$(row_of "$DRIFT" 1)"
assert_grep "B2 row 2 is addressable" "Missing context" "$(row_of "$DRIFT" 2)"
assert_grep "B3 row 3 is addressable" "Ambiguity" "$(row_of "$DRIFT" 3)"
assert_grep "B4 row 4 (a type outside the enum) is addressable" "Unstated rationale" "$(row_of "$DRIFT" 4)"
assert_eq "B5 row 5 is out of range" "" "$(row_of "$DRIFT" 5)"
# The current status is read from the 4th cell of the found row, as Step 5b does.
assert_eq "B6 the found row's Status cell reads as written" "open" \
  "$(row_of "$DRIFT" 2 | awk -F'|' '{print $5}' | sed 's/^ *//; s/ *$//')"

echo "C. other shapes of the table"
PASSED="$HEAD
| (none) | — | — | passed |$TAIL"
assert_grep "C1 the (none)/passed marker row is row 1" "passed" "$(row_of "$PASSED" 1)"
FIVE='### Clarity Surface(idd-clarify run 2026-09-08T08:00:00Z, unattended)

| Type | Source | Question for you | Status | Reason |
|:---|:---:|---|---|---:|
| terminology | "a" | ? | deferred | unattended-auto-Step-4.6-deferred |
| ambiguity | "b" | ? | deferred | unattended-auto-Step-4.6-deferred |'
assert_grep "C2 a five-column table with aligned separator: row 2" '"b"' "$(row_of "$FIVE" 2)"
NOSEP='### Clarity Surface

no table here, only prose | with a pipe'
assert_eq "C3 a block with no table has no rows" "" "$(row_of "$NOSEP" 1)"
TWO_TABLES="$HEAD
| terminology | \"a\" | ? | surfaced |

Some prose, then an unrelated table inside the same block:

| x | y |
|---|---|
| not | a clarity row |$TAIL"
assert_eq "C4 only the first table of the block is indexed" "" "$(row_of "$TWO_TABLES" 2)"

echo "D. where the block ends (#322 defect 2)"
BLOCK_OUT=$(clarify_block "$CANON")
refute_grep "D1 idd-clarify: the block stops before '## Current Status'" "Current Status" "$BLOCK_OUT"
refute_grep "D2 idd-clarify: …so the later table is not in it" "look at what surfaced" "$BLOCK_OUT"
assert_grep "D3 idd-clarify: the block still holds its own rows" "missing-context" "$BLOCK_OUT"
assert_eq "D4 idd-clarify: a row index past the block does not reach the later table" "" "$(row_of "$CANON" 5)"

ALL_RESOLVED="$HEAD
| terminology | \"a\" | ? | resolved @ 2026-09-08T09:00:00Z |$TAIL"
assert_eq "D5 idd-diagnose: a 'surfaced' cell under '## Current Status' is not counted" "0" "$(diagnose_surfaced "$ALL_RESOLVED")"
assert_eq "D6 idd-diagnose: the block's own surfaced rows are counted" "2" "$(diagnose_surfaced "$CANON")"
H1_AFTER="$HEAD
| terminology | \"a\" | ? | resolved |

# Appendix

| a | surfaced |"
assert_eq "D7 idd-diagnose: a level-1 heading ends the block too" "0" "$(diagnose_surfaced "$H1_AFTER")"
H4_INSIDE="$HEAD
| terminology | \"a\" | ? | surfaced |

#### note
| extra | surfaced |"
assert_eq "D8 idd-diagnose: a level-4 heading does not end the block (unchanged)" "2" "$(diagnose_surfaced "$H4_INSIDE")"

echo "E. a body saved in the browser has CRLF line ends (#343)"
CRLF="$(printf '%s' "$CANON" | sed "s/$/$(printf '\r')/")"
assert_eq "E1 the rows are still addressable" '| ambiguity | "b" | both? | resolved @ 2026-09-08T09:00:00Z |' "$(row_of "$CRLF" 2)"
assert_eq "E2 the block still ends before the next section" "" "$(row_of "$CRLF" 4)"

echo "F. a new block is checked before it is written (#343)"
# spectra-scenario: idd-clarify / the model writes a type of its own / what the check of a new block refuses
cb() { printf '%b\n' "$1" | python3 -I "$PLUGIN/scripts/clarity-gate.py" --check-block >"$TMP/cb.out" 2>"$TMP/cb.err"; printf '%s' "$?"; }
H4='### Clarity Surface(idd-clarify run T)\n\n| Type | Source | Question for you | Status |\n|---|---|---|---|\n'
assert_eq "F1 the three classes, surfaced" 0 "$(cb "$H4| terminology | \"a\" | ? | surfaced |\n| ambiguity | \"b\" | ? | surfaced |\n| missing-context | \"c\" | ? | surfaced |")"
assert_eq "F2 the empty marker" 0 "$(cb "$H4| (none) | — | no issues detected | passed |")"
assert_eq "F3 the unattended table" 0 "$(cb '### Clarity Surface(idd-clarify run T, unattended)\n\n| Type | Source | Question for you | Status | Reason |\n|---|---|---|---|---|\n| terminology | "a" | ? | deferred | unattended-auto-Step-4.6-deferred |')"
assert_eq "F4 a type in bold with a suffix" 1 "$(cb "$H4| **Terminology — x** | \"a\" | ? | surfaced |")"
assert_grep "F5 … the message names the row and the types" 'row 1: Type "**Terminology — x**"' "$(cat "$TMP/cb.err")"
assert_eq "F6 a type outside the list" 1 "$(cb "$H4| unstated-rationale | \"a\" | ? | surfaced |")"
assert_eq "F7 a status outside the list" 1 "$(cb "$H4| ambiguity | \"a\" | ? | open |")"
assert_eq "F8 no table" 1 "$(cb '### Clarity Surface(x)\n\nnothing found')"
assert_eq "F9 a table without a Status column" 1 "$(cb '### Clarity Surface(x)\n\n| Type | Source |\n|---|---|\n| ambiguity | a |')"
assert_eq "F10 no block" 1 "$(cb 'text')"
assert_eq "F11 a table without rows" 1 "$(cb "$H4")"
# PR #853 review: a second Status column hid the value of the row; text outside the block was written too
assert_eq "F13 two Status columns" 1 "$(cb '### Clarity Surface(x)\n\n| Type | Status | Status |\n|---|---|---|\n| ambiguity | surfaced | open |')"
assert_eq "F14 a section after the block" 1 "$(cb "$H4| ambiguity | \"a\" | ? | surfaced |\n\n## Notes\n\ntext")"
assert_eq "F15 text before the block" 1 "$(cb "intro\n\n$H4| ambiguity | \"a\" | ? | surfaced |")"
assert_grep "F12 idd-clarify runs it on the new block" 'clarity-gate.py" --check-block' "$(cat "$CLARIFY")"

print_summary
