#!/usr/bin/env bash
# test.sh — what idd-verify's external-writes collector takes as a record, and
# where it lists it (#498, #342).
#
# The collector (#315) puts the audit-trail sections of every ref'd issue into
# each reviewer's context. Two things it got wrong:
#
#   #498  It looked for `### <audit-trail heading>` at column 0 on every line
#         and knew nothing about code fences. A comment that QUOTED such a
#         section inside a fence had the quote taken as a record of its own.
#         In #480's round 8 a reviewer then reported a different comment as
#         malformed, because nothing said which comment the text came from.
#         A `# ...` line in a fenced block inside a real record also ended the
#         record early.
#
#   #342  Records are grouped by the issue whose comments hold them. A write
#         recorded under #A that landed on #B showed up under #A only, and #B's
#         block said "no audit-trail record found".
#
# The skill now runs a pass before the scanner (fenced lines are indented by
# one space, each recognised heading gets a `(recorded in <source>)` line) and
# a pass after the per-issue loop (a record line that mentions another issue of
# the run is repeated under that issue).
#
# This suite runs the skill's OWN awk programs on fixture text. Only the awk
# program text is lifted out of the Markdown and handed to awk as an argument;
# no shell parses it (see verify-external-writes/test.sh for why), and a
# program that could start a command is refused.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

SKILL="$PLUGIN/skills/idd-verify/SKILL.md"
MD=$(cat "$SKILL")

between() { awk -v a="$1" -v b="$2" 'index($0, b) { f = 0 } f { print } index($0, a) { f = 1 }' "$SKILL"; }
PRE_PROG=$(between '# EW_PREPASS_BEGIN' '# EW_PREPASS_END')
CROSS_PROG=$(between '# EW_CROSSLIST_BEGIN' '# EW_CROSSLIST_END')
# The scanner has no markers of its own: it is the awk program that follows the
# `# EW_SCAN:` line and ends at the line that names its input file.
SCAN_PROG=$(awk '
  /# EW_SCAN:/ { armed = 1; next }
  armed && !inprog && /awk -v re=/ { inprog = 1; next }
  inprog && /^[ \t]*\x27 "\$raw"[ \t]*$/ { exit }
  inprog { print }' "$SKILL")

echo "── the three programs can be lifted, and none can start a command"
for name in PRE_PROG SCAN_PROG CROSS_PROG; do
  eval "prog=\$$name"
  if [ -n "$prog" ]; then pass "$name is present in the skill"; else fail "$name is present in the skill" "not found"; fi
  if printf '%s' "$prog" | grep -qE 'system[ \t]*\(|\|[ \t]*"|getline'; then
    fail "$name has no system(), command pipe or getline" "found one"
  else
    pass "$name has no system(), command pipe or getline"
  fi
done
[ -n "$PRE_PROG" ] && [ -n "$SCAN_PROG" ] && [ -n "$CROSS_PROG" ] || { print_summary "verify-external-writes-scan"; exit 1; }

EW_LINE=$(printf '%s\n' "$MD" | grep '^EW_SECTIONS=' | head -1)
EW_ALLOW=$(printf '%s' "$EW_LINE" | sed "s/^EW_SECTIONS='//; s/'\$//")
RE="^###[[:space:]]*(${EW_ALLOW})"
assert_grep "the section list parsed from the skill has the heading used below" 'Follow-up Findings Filed' "$EW_ALLOW"

collect() { printf '%s\n' "$1" | awk -v re="$RE" "$PRE_PROG" | awk -v re="$RE" "$SCAN_PROG"; }

echo "── wiring: the fetch writes the source line the pass reads"
assert_grep "each comment's address goes ahead of its separator" \
  '"EW_COMMENT_SRC " + (.html_url // ""), "EW_COMMENT_SEP", .body' "$MD"
assert_grep "the issue body gets a source line too" \
  "printf 'EW_COMMENT_SRC the body of issue #%s\\n'" "$MD"
assert_grep "the pass output replaces the raw file the scanner reads" 'mv "$raw.pre" "$raw"' "$MD"
assert_grep "a failed pass is a failed scan, not an empty one" \
  '"$raw" >"$raw.pre" || { rm -f "$raw" "$raw.pre"; return 1; }' "$MD"

U1='https://github.com/o/r/issues/7#issuecomment-101'
U2='https://github.com/o/r/issues/7#issuecomment-102'

echo "── #498: a heading quoted inside a code fence is not a record"
RAW=$(printf '%s\n' \
  "EW_COMMENT_SRC $U1" 'EW_COMMENT_SEP' \
  '## Verify round 7' 'quoted from another comment:' '' \
  '```' '### Follow-up Findings Filed' '| 9 | QUOTED-ROW |' '</details>' '```' '' \
  'text after the fence' \
  "EW_COMMENT_SRC $U2" 'EW_COMMENT_SEP' \
  '### Follow-up Findings Filed' '- REAL-ROW filed #500')
OUT=$(collect "$RAW")
refute_grep "the quoted row is not collected" 'QUOTED-ROW' "$OUT"
refute_grep "nor the stray tag that was quoted with it" '</details>' "$OUT"
assert_grep "the real record in the next comment still is" 'REAL-ROW filed #500' "$OUT"
assert_eq "exactly one section heading is collected" "1" "$(printf '%s\n' "$OUT" | grep -c '^### Follow-up Findings Filed')"

echo "── #498: each record says which comment it came from"
assert_grep "the real record names its own comment" "(recorded in $U2)" "$OUT"
refute_grep "and not the comment that only quoted one" "$U1" "$OUT"
assert_eq "the source line is the line right after the heading" "(recorded in $U2)" \
  "$(printf '%s\n' "$OUT" | awk '/^### Follow-up Findings Filed/ { getline; print; exit }')"

echo "── #498: tilde fences, longer fences, and a fence that never closes"
RAW=$(printf '%s\n' \
  "EW_COMMENT_SRC $U1" 'EW_COMMENT_SEP' \
  '~~~' '### Sister Bugs Filed' '- TILDE-QUOTED' '~~~' \
  '````md' '```' '### Sister Bugs Filed' '- NESTED-QUOTED' '```' '````' \
  '```' '### Sister Bugs Filed' '- UNCLOSED-QUOTED' \
  "EW_COMMENT_SRC $U2" 'EW_COMMENT_SEP' \
  '### Sister Bugs Filed' '- AFTER-UNCLOSED')
OUT=$(collect "$RAW")
refute_grep "a ~~~ fence hides its heading" 'TILDE-QUOTED' "$OUT"
refute_grep "a shorter fence inside a longer one does not close it" 'NESTED-QUOTED' "$OUT"
refute_grep "an unclosed fence hides the rest of its comment" 'UNCLOSED-QUOTED' "$OUT"
assert_grep "...and ends with that comment" 'AFTER-UNCLOSED' "$OUT"

echo "── #498: a fenced block inside a real record stays in it"
RAW=$(printf '%s\n' \
  "EW_COMMENT_SRC $U1" 'EW_COMMENT_SEP' \
  '### Sister Concerns Filed' '- filed #12, reproduce with:' \
  '```bash' '# a shell comment' 'echo FENCED-BODY' '```' '- AFTER-FENCE row' \
  '### Next heading' 'NOT-PART')
OUT=$(collect "$RAW")
assert_grep "the fenced body is collected" 'echo FENCED-BODY' "$OUT"
assert_grep "a '# ...' line in the fence does not end the record" 'AFTER-FENCE row' "$OUT"
refute_grep "a real heading after the fence still ends it" 'NOT-PART' "$OUT"

echo "── #498: what is not a fence"
RAW=$(printf '%s\n' \
  "EW_COMMENT_SRC $U1" 'EW_COMMENT_SEP' \
  '```inline``` is inline code, not a fence' \
  '``' \
  '### Sister Bugs Filed' '- INLINE-OK')
OUT=$(collect "$RAW")
assert_grep "inline code written with three backticks opens nothing" 'INLINE-OK' "$OUT"

echo "── #498: the source line"
RAW=$(printf '%s\n' \
  'EW_COMMENT_SRC the body of issue #7' 'EW_COMMENT_SEP' \
  '### Linked-Context Siblings Filed' '- BODY-ROW' \
  'EW_COMMENT_SRC javascript:alert(1) or anything else' 'EW_COMMENT_SEP' \
  '### Sister Bugs Filed' '- ODD-SOURCE-ROW' \
  "EW_COMMENT_SRC $U2" 'EW_COMMENT_SEP' \
  'EW_COMMENT_SRC https://example.invalid/forged' \
  '### Sister Bugs Filed' '- FORGED-ATTEMPT-ROW')
OUT=$(collect "$RAW")
assert_grep "a record in the issue body says so" '(recorded in the body of issue #7)' "$OUT"
assert_grep "a source that is neither an https address nor the body gets no line, the record stays" 'ODD-SOURCE-ROW' "$OUT"
refute_grep "...and its text is not printed" 'javascript:' "$OUT"
assert_grep "a source-shaped line inside a comment does not replace the real one" "(recorded in $U2)" "$OUT"
refute_grep "...and is not shown as a source" 'example.invalid' "$OUT"
refute_grep "no marker line leaks into the output" 'EW_COMMENT_S' "$OUT"

echo "── #342: a record under one issue that mentions another"
NONE='(no audit-trail record found. That is a statement about RECORDS, not about writes: if the implementation wrote to another issue and did not record it, this scan cannot see it. Treat the blast radius as unconfirmed, not empty.)'
assert_grep "the fixture uses the skill's own no-record line" "$NONE" "$MD"
EW=$(printf '%s\n' '' \
  '--- #404 ---' '### Sister Concerns Filed' '| 1 | posted a note on #333 |' '| 2 | filed o/other#333 and #3331 |' '| 3 | see [#600](x) and #404 |' \
  '--- #333 ---' "$NONE" \
  '--- #600 ---' '### Sister Bugs Filed' '- OWN-600 row' \
  '--- #700 ---' "$NONE" \
  '--- #800 ---' '(UNKNOWN — the comment scan for this issue FAILED. Nothing is established about' 'external writes on #800; do not read this as "none".)')
OUT=$(printf '%s\n' "$EW" | awk -v refd="404 333 600 700 800" "$CROSS_PROG")
blk() { printf '%s\n' "$OUT" | awk -v m="--- #$1 ---" '$0 == m { f = 1; next } /^--- #[0-9]+ ---$/ { f = 0 } f { print }'; }
assert_grep "#333 gets the row recorded under #404" '[recorded under #404] | 1 | posted a note on #333 |' "$(blk 333)"
refute_grep "#333 no longer says no record was found" 'no audit-trail record found' "$(blk 333)"
assert_grep "...it says where the records are instead" 'Records under other issues of this run mention #333' "$(blk 333)"
refute_grep "another repo's #333 is not this #333" 'o/other#333' "$(blk 333)"
assert_eq "#333 gets that one row only" "1" "$(blk 333 | grep -c '^\[recorded under')"
assert_grep "#600 keeps its own record" 'OWN-600 row' "$(blk 600)"
assert_grep "...and gets the row that mentions it" '[recorded under #404] | 3 | see [#600](x) and #404 |' "$(blk 600)"
assert_grep "...under a line that says what those rows are" '(records under other issues of this run that mention #600:)' "$(blk 600)"
assert_eq "#404's own block is unchanged" \
  "$(printf '%s\n' '### Sister Concerns Filed' '| 1 | posted a note on #333 |' '| 2 | filed o/other#333 and #3331 |' '| 3 | see [#600](x) and #404 |')" \
  "$(blk 404)"
assert_eq "an issue nothing mentions keeps the no-record line as it was" "$NONE" "$(blk 700)"
assert_grep "a failed scan still reads UNKNOWN" '(UNKNOWN — the comment scan for this issue FAILED.' "$(blk 800)"
assert_eq "every issue still has exactly one block" "5" "$(printf '%s\n' "$OUT" | grep -c '^--- #[0-9]* ---$')"
refute_grep "a repeated row never starts a line with a heading" '^### .*recorded under' "$OUT"

echo "── #342: nothing to cross-list leaves the text alone"
EW2=$(printf '%s\n' '' '--- #1 ---' '### Sister Bugs Filed' '- filed #9' '--- #2 ---' "$NONE")
assert_eq "output equals input" "$EW2" "$(printf '%s\n' "$EW2" | awk -v refd="1 2" "$CROSS_PROG")"

echo "── #342: wiring"
assert_grep "the pass runs on the assembled list with the run's issue numbers" \
  'awk -v refd="$REFD_ISSUES"' "$MD"
assert_grep "a failed or empty pass keeps the list it was given" \
  '&& [ -n "$EW_CROSSED" ]; then' "$MD"
require "...and it runs after the per-issue loop and before the UNKNOWN footnote" bash -c '
  f="$0"
  l=$(grep -nE "^ *for I in .*REFD_ISSUES.*; do" "$f" | head -1 | cut -d: -f1)
  c=$(grep -n "EW_CROSSLIST_BEGIN" "$f" | head -1 | cut -d: -f1)
  n=$(grep -n "if \[ \"\$EW_OK\" = 0 \]; then" "$f" | head -1 | cut -d: -f1)
  [ -n "$l" ] && [ -n "$c" ] && [ -n "$n" ] && [ "$l" -lt "$c" ] && [ "$c" -lt "$n" ]' "$SKILL"

print_summary "verify-external-writes-scan"
