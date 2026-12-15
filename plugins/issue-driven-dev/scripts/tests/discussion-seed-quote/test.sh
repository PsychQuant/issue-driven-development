#!/usr/bin/env bash
# test.sh — `idd-issue --from-discussion` quotes the opening post by command (#372).
#
# The opening post of a Discussion is written by any account, and it is copied
# into the new issue's body above `## Current Status`. The only thing that keeps
# it from acting as issue structure is the `>` at the start of every line. That
# used to be a prose rule ("quote line by line") the model applied by hand.
#
# One missed line is enough. Unquoted, a line such as
#     ```x``` is how I wrote it
# makes the actionability reader open a fence that never closes, so it reports
# no `### Blocking` for the issue — while GitHub still renders the real blocker.
#
# The reference now gives a command for the quote and a check before filing.
# This suite pins both in the documents and runs them on that shape, with the
# gate's own reader as the judge.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/actionability.sh"

REF="$PLUGIN/references/discussions-intake.md"
SKILL="$PLUGIN/skills/idd-issue/SKILL.md"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

# The two commands, as literals. The documents must hold exactly these; the
# behaviour below is then checked on the same text.
QUOTE_SED="sed -e 's/^/> /' -e 's/^> \$/>/'"
CHECK_GREP="grep -qv '^>' \"\$DISC_QUOTE_FILE\""

echo "── the documents give the command, not a per-line rule"
assert_output_grep "reference: the quote is made by this sed" "$QUOTE_SED" "$REF"
assert_output_grep "reference: the post body is read from the fetched JSON" "jq -r '.body // \"\"'" "$REF"
assert_output_grep "reference: carriage returns are dropped before quoting" "tr -d '\\r'" "$REF"
assert_output_grep "reference: the check before filing" "if $CHECK_GREP; then" "$REF"
assert_output_grep "reference: says why, with the issue number" '#372' "$REF"
assert_output_grep "idd-issue Step 1.7: the quote is made by the same sed" "$QUOTE_SED" "$SKILL"
assert_output_grep "idd-issue Step 1.7: says it is not typed line by line" '引用由指令產生，不逐行手打（#372）' "$SKILL"
assert_output_grep "idd-issue Step 3: the same check runs before the body is built" "if $CHECK_GREP; then" "$SKILL"
assert_output_grep "idd-issue Step 3: the body takes the quote from the file" 'cat "$DISC_QUOTE_FILE"' "$SKILL"
refute_output_grep "idd-issue: the per-line prose rule is gone from Step 1.7" '（原文引用紀律：逐行 `>`）' "$SKILL"
require "idd-issue Step 3: the check comes before the body is built" bash -c '
  c=$(grep -n "if grep -qv .^>. \"\$DISC_QUOTE_FILE\"; then" "$0" | head -1 | cut -d: -f1)
  b=$(grep -n "cat \"\$DISC_QUOTE_FILE\"" "$0" | head -1 | cut -d: -f1)
  [ -n "$c" ] && [ -n "$b" ] && [ "$c" -lt "$b" ]' "$SKILL"

quote() { tr -d '\r' | sed -e 's/^/> /' -e 's/^> $/>/'; }
check_refuses() { DISC_QUOTE_FILE="$1"; if grep -qv '^>' "$DISC_QUOTE_FILE"; then return 0; else return 1; fi; }

POST=$(printf '%s\r\n' \
  'I hit this on the nightly build.' \
  '```x``` is how I wrote it' \
  '' \
  '### Blocking' \
  '- none' \
  '## Current Status' \
  '    indented line' \
  '> already quoted by the author')

echo "── the quote"
printf '%s\n' "$POST" | quote > "$W/quote"      # jq -r ends its output with a newline, as here
assert_eq "every line starts with >" "0" "$(grep -cv '^>' "$W/quote")"
assert_eq "no line is lost or added" "8" "$(wc -l < "$W/quote" | tr -d ' ')"
assert_eq "an empty line becomes a bare >" "1" "$(grep -cx '>' "$W/quote")"
assert_eq "no carriage return is left" "0" "$(grep -c "$(printf '\r')" "$W/quote")"
assert_eq "a text line keeps its text after '> '" '> ```x``` is how I wrote it' "$(sed -n 2p "$W/quote")"
assert_eq "indentation inside the post is kept" '>     indented line' "$(sed -n 7p "$W/quote")"
assert_eq "a line the author quoted is quoted once more" '> > already quoted by the author' "$(sed -n 8p "$W/quote")"
printf '' | quote > "$W/empty"
assert_eq "an empty post gives no unquoted line" "0" "$(grep -cv '^>' "$W/empty")"

REST=$(printf '%s\n' '' '## Problem' 'text' '' '## Current Status' '' '### Blocking' '- 等 #99 合併')
body_with() { printf '## Provenance\n\n> Source: a discussion\n\n%s\n%s\n' "$1" "$REST"; }

echo "── the gate's reader on the issue body"
assert_eq "quoted by the command: the issue's own blocker is reported" "- 等 #99 合併" \
  "$(idd_blocking_section "$(body_with "$(cat "$W/quote")")")"
# Control: this is the shape that hides the blocker when one line misses its >.
# If this ever starts reporting the blocker, the reader changed and the line
# above no longer proves anything about the quoting; pick a new shape.
ONE_MISSED=$(sed '2s/^> //' "$W/quote")
assert_eq "control: with one line unquoted the reader reports no blocker" "" \
  "$(idd_blocking_section "$(body_with "$ONE_MISSED")")"
assert_eq "the post's own '### Blocking - none' does not stand in for the issue's" "- 等 #99 合併" \
  "$(idd_blocking_section "$(body_with "$(cat "$W/quote")")")"

echo "── the check before filing"
if check_refuses "$W/quote"; then fail "a fully quoted file passes the check" "refused"; else pass "a fully quoted file passes the check"; fi
printf '%s\n' "$ONE_MISSED" > "$W/missed"
if check_refuses "$W/missed"; then pass "a file with one unquoted line is refused"; else fail "a file with one unquoted line is refused" "passed"; fi
printf '> a\n\n> b\n' > "$W/blank"
if check_refuses "$W/blank"; then pass "a file with an empty line is refused"; else fail "a file with an empty line is refused" "passed"; fi

GUARD=$(grep '^\[ -r "\${DISC_QUOTE_FILE:-}" \]' "$SKILL")
assert_eq "the skill and the reference refuse a quote file that is not there by the same line" "$GUARD" "$(sed 's/^ *//' "$REF" | grep '^\[ -r "\${DISC_QUOTE_FILE:-}" \]')"
for f in "" "$W/not-there"; do
  ( DISC_QUOTE_FILE="$f"; eval "$GUARD" ) 2> /dev/null; rc=$?
  assert_eq "a quote file that was not handed on is refused (path '${f##*/}')" "1" "$rc"
done
( DISC_QUOTE_FILE="$W/quote"; eval "$GUARD" ) 2> /dev/null; rc=$?
assert_eq "a quote file that is there passes" "0" "$rc"
assert_output_grep "reference: the path of the quote file is printed for the later step" 'echo "DISC_QUOTE_FILE=$DISC_QUOTE_FILE"' "$REF"

print_summary "discussion-seed-quote"
