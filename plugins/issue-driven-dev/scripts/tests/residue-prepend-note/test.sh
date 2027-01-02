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

# --- the --jq program of the DIAG_PICK statement, as written -----------------
# From the line after `DIAG_PICK=$(gh issue view` (which opens `--jq '`) to the
# line that closes it with `')`.
awk '
  /^DIAG_PICK=\$\(gh issue view/ { on = 1; next }
  on {
    line = $0
    if (!started) { sub(/^[[:space:]]*--jq \047/, "", line); started = 1 }
    if (line ~ /\047\)[[:space:]]*$/) { sub(/\047\)[[:space:]]*$/, "", line); print line; exit }
    print line
  }
' "$SKILL" > "$TMP/prog.jq"
require "the DIAG_PICK --jq program was found in Step 3.6" test -s "$TMP/prog.jq"
assert_output_grep "it is the Diagnosis selector" 'p{N}]*diagnosis[' "$TMP/prog.jq"
refute_output_grep "it no longer reads only line 1 of the comment" 'split("\n")[0]' "$TMP/prog.jq"

# --- the Residue extraction that consumes DIAG_BODY, as written --------------
awk '
  /^(FOLD_END|RESIDUE_CONTENT)=\$\(printf/ { on = 1; last = /^RESIDUE/ }
  on { print; if ($0 !~ /\\[[:space:]]*$/) { if (last) exit; on = 0 } }
' "$SKILL" > "$TMP/residue.sh"
require "the RESIDUE_CONTENT statement was found" test -s "$TMP/residue.sh"

comment() { # createdAt body [association] [viewerDidAuthor] -> one JSON object
  jq -n --arg at "$1" --arg body "$2" --arg a "${3:-OWNER}" --argjson v "${4:-false}" '{createdAt: $at, body: $body, authorAssociation: $a, viewerDidAuthor: $v}'
}
pick_diag() { # comment-json... -> {body, passed}
  printf '%s\n' "$@" | jq -s '{comments: .}' | jq -f "$TMP/prog.jq"
}
select_diag() { pick_diag "$@" | jq -r .body; } # comment-json... -> the selected body on stdout
residue_of() { # body -> RESIDUE_CONTENT
  CLAUDE_PLUGIN_ROOT="$PLUGIN" DIAG_BODY="$1" bash -c "$(cat "$TMP/residue.sh")"'; printf "%s" "$RESIDUE_CONTENT"' 2> "$TMP/err"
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
OUT=$(printf '%s\n' '{"createdAt":"2026-10-01T00:00:00Z","body":null}' | jq -s '{comments: .}' | jq -r -f "$TMP/prog.jq" 2>&1 | jq -r .body)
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

echo "F. whose Diagnosis (#814)"
# spec-example: idd-close-residue-acknowledgement / whose Diagnosis Step 3.6 reads
FOREIGN='## Diagnosis

### Residue
(none)'
for a in NONE CONTRIBUTOR FIRST_TIME_CONTRIBUTOR ''; do
  OUT=$(pick_diag "$(comment 2026-10-01T00:00:00Z "$PLAIN")" "$(comment 2026-10-05T00:00:00Z "$FOREIGN" "${a:-null}")")
  assert_eq "F1 a newer Diagnosis by '${a:-an unknown association}' is passed over" "$PLAIN|1" "$(printf '%s' "$OUT" | jq -r '.body + "|" + (.passed | tostring)')"
done
for a in OWNER MEMBER COLLABORATOR; do
  OUT=$(pick_diag "$(comment 2026-10-01T00:00:00Z "$PLAIN")" "$(comment 2026-10-05T00:00:00Z "$FOREIGN" "$a")")
  assert_eq "F2 a newer one by $a is read" "$FOREIGN|0" "$(printf '%s' "$OUT" | jq -r '.body + "|" + (.passed | tostring)')"
done
assert_eq "F3 the account running this reads its own" "$FOREIGN" "$(select_diag "$(comment 2026-10-05T00:00:00Z "$FOREIGN" NONE true)")"
assert_eq "F4 an older untrusted one is not worth a line" 0 "$(pick_diag "$(comment 2026-10-01T00:00:00Z "$FOREIGN" NONE)" "$(comment 2026-10-05T00:00:00Z "$PLAIN")" | jq .passed)"
assert_eq "F5 only an untrusted one: no Diagnosis, and it is counted" "|1" "$(pick_diag "$(comment 2026-10-01T00:00:00Z "$FOREIGN" NONE)" | jq -r '.body + "|" + (.passed | tostring)')"
assert_eq "F6 a later comment by an outsider that is no Diagnosis is not counted" 0 "$(pick_diag "$(comment 2026-10-01T00:00:00Z "$PLAIN")" "$(comment 2026-10-05T00:00:00Z "thanks" NONE)" | jq .passed)"
# spec-example: idd-close-residue-acknowledgement / which headings Step 3.6 takes for a Diagnosis
# What may follow the word is the rule of scripts/lib/diagnosis.py (#458): both are asked about the same tails.
for tail in '' '  ' ' (re-run)' '（重跑）' ' (run 2 (after #7)) ' ' Decisions' ' Decisions (Step 4)' ' (Step 4) Decisions' ' (draft' ': Issue 7' '-readiness gate' ' Update' 'x' ' (a) (b)'; do
  SHARED=$(python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import diagnosis; print(diagnosis.is_diagnosis("## Diagnosis" + sys.argv[2]))' "$PLUGIN/scripts/lib" "$tail")
  OUT=$(select_diag "$(comment 2026-10-05T00:00:00Z "## Diagnosis$tail"$'\n\nnewer')")
  assert_eq "F9 '## Diagnosis$tail': Step 3.6 and the shared rule agree" "$SHARED" "$([ -n "$OUT" ] && echo True || echo False)"
done
OUT=$(select_diag "$(comment 2026-10-01T00:00:00Z "$PLAIN")" "$(comment 2026-10-05T00:00:00Z $'## Diagnosis Decisions (Step 4 confirmation)\n\ndecided')")
assert_eq "F10 a later Diagnosis Decisions comment by the owner does not replace the Diagnosis" "$PLAIN" "$OUT"
# the whole statement as written, with a stub gh
awk '/^DIAG_PICK=/ { on = 1 } on { print } /^\[ "\$\{DIAG_PASSED/ { exit }' "$SKILL" > "$TMP/pick.sh"
run_pick() { # shell comment-json... -> BODY on stdout, stderr in $TMP/err
  local sh="$1"; shift; printf '%s\n' "$@" | jq -s '{comments: .}' > "$TMP/comments.json"
  { echo 'gh() { while [ $# -gt 0 ]; do [ "$1" = --jq ] && { jq -c "$2" "$COMMENTS"; return; }; shift; done; }'; cat "$TMP/pick.sh"; echo 'printf "%s" "$DIAG_BODY"'; } > "$TMP/run.sh"
  [ "$sh" = zsh ] && set -- -f || set --
  COMMENTS="$TMP/comments.json" NUMBER=1 GITHUB_REPO=o/r "$sh" "$@" "$TMP/run.sh" 2> "$TMP/err"
}
TEX='## Diagnosis

### Residue
- $\nu$ and $a \cdot b$'
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || { echo "SKIP: $sh is not installed" >&2; continue; }
  OUT=$(run_pick "$sh" "$(comment 2026-10-01T00:00:00Z "$TEX")" "$(comment 2026-10-05T00:00:00Z "$FOREIGN" NONE)")
  assert_eq "F7 $sh: the block picks the maintainer's comment, backslashes kept" "$TEX" "$OUT"
  assert_output_grep "F7 $sh: ...and says one was passed over" "passed over 1 newer comment(s)" "$TMP/err"
  OUT=$(run_pick "$sh" "$(comment 2026-10-01T00:00:00Z "$TEX")")
  assert_eq "F8 $sh: nothing passed over, nothing printed" "" "$(cat "$TMP/err")"
done

echo "G. a Residue inside the fold of the Diagnosis (#352)"
# spectra-scenario: idd-close-residue-acknowledgement / The Residue is the last section of a folded Diagnosis / what Step 3.6 reads as the Residue
FOOT=$'---\n_Generated by [Claude Code](https://example.com/x)_'   # the two lines a cloud session adds to a comment
PRE=$'### Vagueness Pre-check\n\n- **V1**: 2'
in_fold() { printf '## Diagnosis\n\n### 摘要\n\n- **原因**：x\n\n<details>\n<summary>完整診斷</summary>\n\n### Type\nbug\n\n### Residue\n%s' "$1"; }   # the fold is open: $1 closes it
assert_eq "G1 (none), then the end of the fold" "(none)" "$(residue_of "$(in_fold $'(none)\n\n</details>')")"
assert_eq "G2 … and a Vagueness Pre-check after it" "(none)" "$(residue_of "$(in_fold $'(none)\n\n</details>\n\n'"$PRE")")"
assert_eq "G3 … and the two lines of a cloud session" "(none)" "$(residue_of "$(in_fold $'(none)\n\n</details>\n\n'"$FOOT")")"
assert_eq "G4 … and both" "(none)" "$(residue_of "$(in_fold $'(none)\n\n</details>\n\n'"$FOOT"$'\n\n'"$PRE")")"
assert_eq "G5 a Vagueness Pre-check before the end of the fold" "(none)" "$(residue_of "$(in_fold $'(none)\n\n'"$PRE"$'\n\n</details>')")"
assert_eq "G6 an item, then the end of the fold" "- one thing" "$(residue_of "$(in_fold $'- one thing\n\n</details>')")"
OWN=$'<details>\n<summary>which ones</summary>\n\n- a\n\n</details>'
assert_eq "G7 a fold of its own belongs to the Residue, and so does what follows it" "$(printf '%s\n- another' "$OWN" | awk NF)" "$(residue_of "$(in_fold "$OWN"$'\n\n- another\n\n</details>\n\n'"$FOOT")")"
assert_eq "G8 … also when it opens on one line with its summary" $'<details><summary>s</summary>\n- a\n</details>\n- another' "$(residue_of "$(in_fold $'<details><summary>s</summary>\n\n- a\n\n</details>\n\n- another\n\n</details>')")"
assert_eq "G9 … and when it stands on one line" $'<details><summary>s</summary>a</details>\n- another' "$(residue_of "$(in_fold $'<details><summary>s</summary>a</details>\n- another\n\n</details>')")"
assert_eq "G10 a sentence that names the tag is kept" '- `</details>` at the end of a comment' "$(residue_of "$(in_fold $'- `</details>` at the end of a comment\n\n</details>')")"
assert_eq "G11 CRLF" "(none)" "$(residue_of "$(in_fold $'(none)\n\n</details>\n\n'"$FOOT" | sed 's/$/\r/')")"
assert_eq "G12 without a fold the section ends where it did" "- one thing" "$(residue_of $'## Diagnosis\n\n### Residue\n- one thing\n\n'"$PRE")"
# a </details> that does not close the fold ends nothing: the last item is read, with the fold and without it (PR #1012, round 1)
while IFS='|' read -r name text; do
  text="$(printf '%b' "$text")"
  assert_eq "G13 in the fold, $name: the last item is read" "- two" "$(residue_of "$(in_fold "$text"$'\n\n- two\n\n</details>\n\n'"$FOOT")" | tail -n 1)"
  assert_eq "G14 no fold, $name: the last item is read" "- two" "$(residue_of $'## Diagnosis\n\n### Residue\n'"$text"$'\n\n- two' | tail -n 1)"
done <<'EOF'
a <details> in a list item|- one <details>\n\n  x\n\n</details>
a <details> in a list item, closed in it|- one\n\n  <details>\n  <summary>s</summary>\n\n  x\n\n  </details>
an indented <details>|  <details>\n<summary>s</summary>\n\nx\n\n</details>
a </details> in a code block|```html\n</details>\n```
upper case|<DETAILS>\n<summary>s</summary>\n\nx\n\n</DETAILS>
two that open on one line|<details><summary>s</summary><details>\n\nx\n\n</details>\n\n</details>
EOF
assert_eq "G15 text right above the </details> of the fold" "- one" "$(residue_of "$(in_fold $'- one\n</details>\n\n'"$FOOT")")"
# python3 without markdown-it-py: a later one on PATH that has it is asked (#580); when there is none, the step says what is missing
mkdir "$TMP/nopkg" "$TMP/tools"; printf '#!/bin/sh\nexec "%s" -S "$@"\n' "$(command -v python3)" > "$TMP/nopkg/python3"; chmod +x "$TMP/nopkg/python3"
for t in bash sed grep awk head; do ln -s "$(command -v "$t")" "$TMP/tools/$t"; done   # the tools of the step, and no python3
awk '/^FOLD_END=/ { on = 1 } on; on && /^fi$/ { exit }' "$SKILL" > "$TMP/step.sh"   # from the fold to the decision
step_with() { # PATH, body → RESIDUE_TRIGGER, and below it RESIDUE_CONTENT or the reason
  PATH="$1" PYTHONNOUSERSITE=1 CLAUDE_PLUGIN_ROOT="$PLUGIN" DIAG_READ=yes DIAG_BODY="$2" bash -c "$(cat "$TMP/step.sh")"'; printf "%s\n%s" "$RESIDUE_TRIGGER" "${AUDIT_REASON:-$RESIDUE_CONTENT}"' 2> "$TMP/err"
}
ONE="$(in_fold $'- one\n\n</details>')"
assert_eq "G16 the first python3 has no parser, a later one has: the Residue is read" $'true\n- one' "$(step_with "$TMP/nopkg:$PATH" "$ONE")"
OUT="$(step_with "$TMP/nopkg:$TMP/tools" "$ONE")"
assert_grep "G17 no python3 on PATH has it, a fold: whether there is a Residue is not known" "whether it declared a Residue is not known" "$OUT"
assert_grep "G18 … the reason is the missing parser" "markdown-it-py" "$OUT"; refute_grep "… not that the comments could not be read" "comments could not be read" "$OUT$(cat "$TMP/err")"
assert_output_grep "G19 … and the person reads it at once" "⚠ Step 3.6: the fold" "$TMP/err"
assert_eq "G20 no parser, no fold: read as before" $'true\n- one' "$(step_with "$TMP/nopkg:$TMP/tools" $'## Diagnosis\n\n### Residue\n- one')"

print_summary
