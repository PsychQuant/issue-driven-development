#!/usr/bin/env bash
# Test: idd-close Step 3.6 still finds a Diagnosis comment after
# `/idd-edit --prepend-note` put an errata above it (#365).
#
# WHY THIS EXISTS
#
# Step 3.6 picked the latest Diagnosis comment by testing line 1 of each
# comment against a Diagnosis heading. `--prepend-note` writes
#
#   > ⚠️ **Edit 2026-10-04**: <reason>
#   <blank>
#   ---
#   <blank>
#   ## Diagnosis …
#
# so the heading moves to line 5 and the comment stopped being a Diagnosis
# comment as far as Step 3.6 could tell: the residue acknowledgement was
# skipped and the audit trail said "no comment leads with a Diagnosis heading".
#
# This suite cuts the `--jq` program out of the skill as written and runs it
# over fixture comment lists, then feeds the selected body to the skill's own
# Residue extraction.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

SKILL="$PLUGIN/skills/idd-close/SKILL.md"
TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

command -v jq >/dev/null 2>&1 || { echo "FATAL: jq is required" >&2; exit 1; }

# --- the --jq program of the DIAG_BODY statement, as written -----------------
# From the line after `DIAG_BODY=$(gh issue view` (which opens `--jq '`) to the
# line that closes it with `')`.
awk '
  /^DIAG_BODY=\$\(gh issue view/ { on = 1; next }
  on {
    line = $0
    if (!started) { sub(/^[[:space:]]*--jq \047/, "", line); started = 1 }
    if (line ~ /\047\)[[:space:]]*$/) { sub(/\047\)[[:space:]]*$/, "", line); print line; exit }
    print line
  }
' "$SKILL" > "$TMP/prog.jq"
require "the DIAG_BODY --jq program was found in Step 3.6" test -s "$TMP/prog.jq"
assert_output_grep "it is the Diagnosis selector" 'diagnosis"; "i"' "$TMP/prog.jq"
refute_output_grep "it no longer reads only line 1 of the comment" 'split("\n")[0]' "$TMP/prog.jq"

# --- the Residue extraction that consumes DIAG_BODY, as written --------------
awk '
  /^RESIDUE_CONTENT=\$\(printf/ { on = 1 }
  on { print; if ($0 !~ /\\[[:space:]]*$/) exit }
' "$SKILL" > "$TMP/residue.sh"
require "the RESIDUE_CONTENT statement was found" test -s "$TMP/residue.sh"

comment() { # createdAt body  -> one JSON object
  jq -n --arg at "$1" --arg body "$2" '{createdAt: $at, body: $body}'
}
select_diag() { # comment-json... -> the selected body on stdout
  printf '%s\n' "$@" | jq -s '{comments: .}' | jq -r -f "$TMP/prog.jq"
}
residue_of() { # body -> RESIDUE_CONTENT
  DIAG_BODY="$1" bash -c "$(cat "$TMP/residue.sh")"'; printf "%s" "$RESIDUE_CONTENT"'
}

PLAIN='## Diagnosis

### Root cause
x

### Residue
- the retry path is still untested'

NOTE='> ⚠️ **Edit 2026-10-04**: the root cause paragraph named the wrong file

---

'
MARKER='

<!-- idd:edit mode=prepend-note -->'

echo "A. the comment Step 3.6 always found"
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$PLAIN")")
assert_eq "A1 a plain Diagnosis comment is selected" "$PLAIN" "$OUT"
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "Looks good to me.")" "$(comment 2026-10-02T00:00:00Z "## Implementation Complete")")
assert_eq "A2 no Diagnosis comment -> empty" "" "$OUT"
for h in '## diagnosis' '##Diagnosis' '   ## 🔍 Diagnosis' '# DIAGNOSIS (round 2)'; do
  OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$h"$'\n\nbody')")
  assert_eq "A3 heading drift still matches (#296): [$h]" "$h"$'\n\nbody' "$OUT"
done

echo "B. after --prepend-note (#365)"
ERRATA="$NOTE$PLAIN$MARKER"
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$ERRATA")")
assert_eq "B1 a prepend-noted Diagnosis comment is selected, whole" "$ERRATA" "$OUT"
assert_eq "B2 its Residue section is read" "- the retry path is still untested" "$(residue_of "$OUT")"

TWICE="> ⚠️ **Edit 2026-10-09**: second note

---

$ERRATA"
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$TWICE")")
assert_eq "B3 two stacked notes are stepped over" "$TWICE" "$OUT"

MULTI='> ⚠️ **Edit 2026-10-04**: the reason ran
onto a second line that is not quoted

---

'"$PLAIN"
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$MULTI")")
assert_eq "B4 a note whose reason spills onto an unquoted line is stepped over" "$MULTI" "$OUT"

# spec-example: idd-close-residue-acknowledgement / the lead line of a comment
MULTI_REF='> ⚠️ **Edit 2026-10-04**: the wrong file was named, see
#365 for the report and
#366

---

'"$PLAIN"
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$MULTI_REF")")
assert_eq "B4b a note whose unquoted continuation lines begin with an issue reference is stepped over (#365)" "$MULTI_REF" "$OUT"
assert_eq "B4c …and its Residue section is read" "- the retry path is still untested" "$(residue_of "$OUT")"
SEVEN='> ⚠️ **Edit 2026-10-04**: reason
####### seven marks are not a heading

---

'"$PLAIN"
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$SEVEN")")
assert_eq "B4d …so is one that begins with seven # marks, which is not a heading either" "$SEVEN" "$OUT"

CRLF=$(printf '%s' "$ERRATA" | sed 's/$/\r/')
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$CRLF")")
assert_grep "B5 a prepend-noted Diagnosis with CRLF line ends is selected" "### Residue" "$OUT"
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$(printf '%s' "$PLAIN" | sed 's/$/\r/')")")
assert_grep "B6 a plain Diagnosis with CRLF line ends is selected (as before)" "### Residue" "$OUT"

echo "C. latest wins, noted or not"
OLD_PLAIN='## Diagnosis

### Residue
(none)'
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$OLD_PLAIN")" "$(comment 2026-10-05T00:00:00Z "$ERRATA")")
assert_eq "C1 the newer, prepend-noted Diagnosis beats an older plain one" "$ERRATA" "$OUT"
OUT=$(select_diag "$(comment 2026-10-05T00:00:00Z "$OLD_PLAIN")" "$(comment 2026-10-01T00:00:00Z "$ERRATA")")
assert_eq "C2 the newer plain Diagnosis beats an older prepend-noted one" "$OLD_PLAIN" "$OUT"

echo "D. what must NOT become a Diagnosis comment"
NOT1="$NOTE"'## Implementation Complete

The Diagnosis was right about the cache.'
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$NOT1")")
assert_eq "D1 a prepend-noted comment with another heading is not selected" "" "$OUT"
NOT2='> ## Diagnosis

I am quoting the heading above to ask a question.'
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$NOT2")")
assert_eq "D2 a Diagnosis heading that is only quoted is not selected" "" "$OUT"
NOT3='> see the earlier comment

Thanks — one question about the plan.

## Diagnosis of my own setup
…'
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$NOT3")")
assert_eq "D3 a quote, then prose, then a Diagnosis-like heading further down is not selected" "" "$OUT"
NOT4='> quoted line

## Plan

---

## Diagnosis'
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$NOT4")")
assert_eq "D4 a --- below another heading is not taken for the note's separator" "" "$OUT"
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "> only a quote")" "$(comment 2026-10-02T00:00:00Z "")" "$(comment 2026-10-03T00:00:00Z $'\n\n')")
assert_eq "D5 quote-only, empty and blank comments select nothing and do not error" "" "$OUT"
OUT=$(printf '%s\n' '{"createdAt":"2026-10-01T00:00:00Z","body":null}' | jq -s '{comments: .}' | jq -r -f "$TMP/prog.jq" 2>&1)
assert_eq "D6 a null body selects nothing and does not error" "" "$OUT"

NOT7='> see the earlier comment
#12 is the related one

## Diagnosis of my own setup'
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$NOT7")")
assert_eq "D7 a quote, an issue reference as prose, then a Diagnosis-like heading with no separator is not selected" "" "$OUT"

echo "E. a Diagnosis that opens with its own quote (no note)"
QUOTED_LEAD='> Source: the user report

## Diagnosis

### Residue
(none)'
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$QUOTED_LEAD")")
assert_eq "E1 a leading quote without a separator is stepped over too" "$QUOTED_LEAD" "$OUT"
SEP_LATER='> Source: the user report

## Diagnosis

text

---

### Residue
- one thing left'
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$SEP_LATER")")
assert_eq "E2 …and a --- further down its body does not hide the heading" "$SEP_LATER" "$OUT"

print_summary
