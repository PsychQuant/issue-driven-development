#!/usr/bin/env bash
# test.sh — unattended-state helper contract (#123/#222)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/unattended-state.sh"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

# default: attended
( unset IDD_ALL_UNATTENDED; is_unattended "$W" ); refute "clean root → attended" test $? -eq 0

# mark → active
mark_unattended "$W" "idd-all"
( unset IDD_ALL_UNATTENDED; is_unattended "$W" ); require "marked → unattended" test $? -eq 0
assert_grep "flag records writer" '"by":"idd-all"' "$(cat "$W/.claude/.idd/state/unattended.json")"

# clear → attended
clear_unattended "$W"
( unset IDD_ALL_UNATTENDED; is_unattended "$W" ); refute "cleared → attended" test $? -eq 0

# env var compat layer wins without file
( export IDD_ALL_UNATTENDED=1; is_unattended "$W" ); require "env var compat layer → unattended" test $? -eq 0

# stale (>24h) → warn + auto-clear + attended
mkdir -p "$W/.claude/.idd/state"
printf '{"active":true,"by":"idd-all","started_at":"2020-01-01T00:00:00Z"}\n' > "$W/.claude/.idd/state/unattended.json"
( unset IDD_ALL_UNATTENDED; is_unattended "$W" 2>"$W/stale-err" ); refute "stale flag → attended" test $? -eq 0
assert_grep "stale warning surfaced" "stale" "$(cat "$W/stale-err")"
assert_file_absent "stale flag auto-cleared" "$W/.claude/.idd/state/unattended.json"

# corrupt json → treated stale
printf 'not-json' > "$W/.claude/.idd/state/unattended.json" 2>/dev/null || true
mkdir -p "$W/.claude/.idd/state"; printf 'not-json' > "$W/.claude/.idd/state/unattended.json"
( unset IDD_ALL_UNATTENDED; is_unattended "$W" 2>/dev/null ); refute "corrupt flag → attended" test $? -eq 0

# ── #483: the posts an unattended run did not send ──
# spec-example: gh-egress-call-sites / what an unattended run does with a post that needs a person
N="$(mktemp -d)"; trap 'rm -rf "$W" "$N"' EXIT
assert_eq "nothing recorded → list prints nothing" "" "$(list_not_sent "$N")"
mark_unattended "$N" "idd-all"
record_not_sent "$N" "comment on #12" "enforce: the review found text to redact"
record_not_sent "$N" "reply on #13
second line" "user-pasted text needs the person's consent"
assert_eq "two posts → two lines, in order, each on one line" \
  "Not sent: comment on #12 — enforce: the review found text to redact|Not sent: reply on #13 second line — user-pasted text needs the person's consent|" \
  "$(list_not_sent "$N" | tr '\n' '|')"
record_not_sent "$N" "" "why" 2>/dev/null; assert_eq "a line that does not say which post is refused (exit 2)" 2 $?
assert_eq "… and adds nothing" 2 "$(list_not_sent "$N" | wc -l | tr -d ' ')"
record_not_sent "$N" "edit of #14" ""
assert_grep "a missing reason is said to be missing" "Not sent: edit of #14 — no reason given" "$(list_not_sent "$N")"
mark_unattended "$N" "idd-all"
assert_eq "a new run starts with an empty list" "" "$(list_not_sent "$N")"
record_not_sent "$N" "comment on #15" "enforce"
clear_unattended "$N"
assert_file_absent "clear removes the list with the flag" "$N/.claude/.idd/state/not-sent.log"
assert_eq "… so the next list is empty" "" "$(list_not_sent "$N")"

print_summary "unattended-state"
