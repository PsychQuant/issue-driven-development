#!/usr/bin/env bash
# test.sh — the stop for an unanswered skipped-confirmation record names a
# Decision comment that lacks its `> **Original**` line (#605).
#
# close-stage and autopilot-rest refuse to go on while a comment records a
# skipped confirmation that no later Decision answered. A comment counts as a
# Decision only when it opens with the Decision heading AND has a
# `> **Original` line. A person who wrote the heading and a plain `>` quote got
# the same stop as before, "no later Decision answered", with nothing to say
# that their comment had been read and why it did not count.
#
# The rule itself is unchanged here (#605 asks for the hint, not for a looser
# rule). What this suite checks is the message: when a comment at or after the
# record opens with the Decision heading but has no `> **Original` line, the
# stop names that comment and the missing line. In every other case the
# message, and whether there is a stop at all, is as before.
#
# cases.py calls lib/intent.py's check_intent directly, with the parts that
# read GitHub or run a shell replaced. No network.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="$(cd "$HERE/../.." && pwd)"
. "$SCRIPTS/lib/assert-helpers.sh"

run_case() { python3 "$HERE/cases.py" "$SCRIPTS" "$1" 2>&1; }

OLD="that no later Decision answered — a person reviews and merges this one"
HINT="opens with a Decision heading but has no"

echo "── the two predicates"
out="$(run_case predicates)"
assert_grep "heading plus Original line is a Decision" "proper True False" "$out"
assert_grep "heading without Original line is heading-only, not a Decision" "bare False True" "$out"
assert_grep "a comment with no Decision heading is neither" "record False False" "$out"

echo "── no Decision at all: the stop reads as before"
out="$(run_case no-decision)"
assert_grep "stops" "STOP a comment records a skipped confirmation" "$out"
assert_grep "message unchanged" "$OLD" "$out"
refute_grep "no hint" "$HINT" "$out"

echo "── a proper Decision after the record: no stop"
out="$(run_case proper-decision)"
assert_grep "passes" "OK " "$out"
refute_grep "no stop" "STOP" "$out"

echo "── heading-only Decision after the record: still a stop, now with the hint"
out="$(run_case heading-only)"
assert_grep "still stops" "STOP a comment records a skipped confirmation" "$out"
assert_grep "says a comment has the heading but not the line" "$HINT" "$out"
assert_grep "names the comment" "comment 91 after it" "$out"
assert_grep "names the missing line" '> **Original**' "$out"
assert_grep "says it does not count" "does not count as a Decision" "$out"
assert_grep "keeps the closing words" "a person reviews and merges this one" "$out"

echo "── the heading with the emoji is recognised the same way"
out="$(run_case heading-only-emoji)"
assert_grep "hint names the comment" "comment 92 after it" "$out"

echo "── two heading-only Decisions: both are named"
out="$(run_case two-heading-only)"
assert_grep "both ids listed" "comment 95, 96 after it" "$out"

echo "── a heading-only Decision followed by a proper one: no stop"
out="$(run_case heading-only-then-proper)"
assert_grep "passes" "OK " "$out"

echo "── cases that must not get the hint"
out="$(run_case heading-only-before-record)"
assert_grep "heading-only before the record: stops" "$OLD" "$out"
refute_grep "heading-only before the record: no hint" "$HINT" "$out"
out="$(run_case heading-only-bot)"
assert_grep "heading-only from a bot: stops" "$OLD" "$out"
refute_grep "heading-only from a bot: no hint" "$HINT" "$out"
out="$(run_case quote-without-heading)"
assert_grep "a quote with no Decision heading: stops" "$OLD" "$out"
refute_grep "a quote with no Decision heading: no hint" "$HINT" "$out"

print_summary "intent-decision-hint"
