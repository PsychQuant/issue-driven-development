#!/usr/bin/env bash
# Test: the rest of idd-issue's --blocked-by / --parent handlers (#359).
#
# WHY THIS EXISTS
#
# #353 fixed the GraphQL mutation in Layer 1. The same handler still had five
# defects that only show when the code is run as written:
#
#   1. Layer 2 built the body with "\n" inside double quotes. bash does not turn
#      that into a newline, so `--blocked-by 50,51` wrote ONE line:
#      `> Blocked by #50\n> Blocked by #51\n\n## Problem` — a blockquote that
#      swallows the body's first heading.
#   2. Nothing de-duplicated: `50,50` wrote two lines and a doubled parent entry.
#   3. stdout was still used: `gh-egress.sh edit` prints the issue URL there, and
#      the --parent handler echoed its "already in parent" note there, while
#      bundle-mode reads the child's number from stdout.
#   4. Targets and the child number were never validated; the list was split
#      with an unquoted $(…), so a value could be globbed, or start with `-`
#      and be read by gh as an option.
#   5. A node ID that could not be looked up was sent anyway, empty.
#
# As in blocked-by-mutation, the checks RUN the snippets out of SKILL.md against
# stubs, and every behaviour check is also run against the old handler, which
# must fail it.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-issue/SKILL.md"
REFDOC="$PLUGIN/references/bundle-flags.md"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/blocked-by-handler-XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT
trap 'exit 130' HUP INT TERM

# ── Harness ──────────────────────────────────────────────────────────────────

snippet() {   # $1 = marker name, $2 = SKILL.md → the lines between its markers
  awk -v a="# >>> $1" -v b="# <<< $1" '$0 == b { f = 0 } f; $0 == a { f = 1 }' "$2"
}

# Run a cut-out snippet only if it is the block it claims to be: both markers
# present once, bounded length, no code fence inside (a fence means the cut ran
# past the block into prose), none of the commands these handlers never use.
safe() {      # $1 = marker name, $2 = snippet file
  [ "$(grep -cxF "# >>> $1" "$SKILL")" = 1 ] && [ "$(grep -cxF "# <<< $1" "$SKILL")" = 1 ] || return 1
  [ -s "$2" ] && [ "$(wc -l < "$2")" -le 80 ] || return 1
  ! grep -q '^```' "$2" || return 1
  ! grep -qE '(^|[;&|(] *)(rm|git|curl|wget|eval|sudo|python3?|source)[[:space:]]' "$2"
}

mkdir -p "$TMP/bin" "$TMP/run" "$TMP/plugin/scripts"
: > "$TMP/run/7"; : > "$TMP/run/8"      # something for an unquoted `*` to expand to

cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
json=""; prev=""
for a in "$@"; do [ "$prev" = --json ] && json="$a"; prev="$a"; done
case "$1 $2:$json" in
  "issue view:id")
    case "$3" in ''|*[!0-9]*) mode=ok ;; *) v="GH_VIEW_$3"; mode="${!v:-ok}" ;; esac
    case "$mode" in
      ok)    echo "NODE_$3" ;;
      empty) : ;;
      fail)  echo "GraphQL: Could not resolve to an Issue with the number of $3. (repository.issue)" >&2; exit 1 ;;
    esac ;;
  "issue view:body")
    # as gh does on an HTTP error: something on stdout, the reason on stderr, not 0
    [ -z "${STUB_BODY_FAIL:-}" ] || { echo '{"message":"Server Error"}'; echo "HTTP 502 (stub)" >&2; exit 1; }
    if [ "$3" = 100 ]; then printf '%s\n' "${STUB_PARENT_BODY:-}"; else printf '%s\n' "${STUB_CHILD_BODY-$ORIGINAL_BODY}"; fi ;;
  "api graphql:")    echo '{"data":{"addBlockedBy":{"issue":{"number":9}}}}' ;;
esac
exit 0
STUB
# gh-egress.sh ends in `exec gh issue edit`, which prints the issue URL on stdout.
cat > "$TMP/plugin/scripts/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
d="$EGRESS_DIR/call-$(( $(find "$EGRESS_DIR" -mindepth 1 -maxdepth 1 -type d | wc -l) + 1 ))"
mkdir -p "$d"
printf '%s %s %s %s\n' "$1" "$2" "$3" "$4" > "$d/head"
prev=""
for a in "$@"; do [ "$prev" = --body ] && printf '%s' "$a" > "$d/body"; prev="$a"; done
echo "https://github.com/owner/repo/issues/$2"
STUB
chmod +x "$TMP/bin/gh" "$TMP/plugin/scripts/gh-egress.sh"

BODY=$(printf '%s\n' '## Problem' 'text')

# run TAG "SNIPPET-FILES" [VAR=value …] → $TMP/{out,err,rc,vars}.TAG, $TMP/gh.log, $TMP/egress/call-N/{head,body}
run() {
  local tag="$1" snips="$2" kv f; shift 2
  rm -rf "$TMP/egress"; mkdir -p "$TMP/egress"; : > "$TMP/gh.log"; rm -f "$TMP/vars.$tag"
  (
    set +u
    cd "$TMP/run" || exit 99
    export PATH="$TMP/bin:$PATH" GH_LOG="$TMP/gh.log" EGRESS_DIR="$TMP/egress" CLAUDE_PLUGIN_ROOT="$TMP/plugin"
    GITHUB_REPO=owner/repo SCRUB_LEVEL=none MENTION_ATTESTED="" PARENT_NUM=100
    CHILD_NUM=9 BLOCKED_BY_LIST="" ORIGINAL_BODY="$BODY"
    export ORIGINAL_BODY
    append_to_task_list() { printf '%s\n%s\n' "$1" "$2"; }   # the skill's own pseudo-function
    for kv in "$@"; do export "$kv"; done
    for f in $snips; do . "$f"; done
    printf '%s|%s' "${BLOCKED_TARGETS-unset}" "${BLOCKED_BY_LIST_FORMATTED-unset}" > "$TMP/vars.$tag"
  ) > "$TMP/out.$tag" 2> "$TMP/err.$tag"
  echo $? > "$TMP/rc.$tag"
}
rc()      { cat "$TMP/rc.$1"; }
edits()   { find "$TMP/egress" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' '; }
gql()     { grep -c '^api graphql' "$TMP/gh.log"; }
body_is() { printf '%s' "$1" | cmp -s - "$TMP/egress/call-1/body"; }

# ── Checks. Each takes the snippet list it should run, so the same function is
#    applied to SKILL.md's handler and to the old one. 0 = behaves correctly. ──

check_newlines() {            # 50,51 → two blockquote lines, a blank line, then the body
  run nl "$1" BLOCKED_BY_LIST=50,51
  [ "$(rc nl)" = 0 ] && [ "$(edits)" = 1 ] &&
  [ "$(cat "$TMP/egress/call-1/head")" = "edit 9 --repo owner/repo" ] &&
  body_is "$(printf '%s\n' '> Blocked by #50' '> Blocked by #51' '' '## Problem' 'text')" &&
  ! grep -qF '\n' "$TMP/egress/call-1/body"
}
check_three_targets() {       # spec scenario "Multiple blocked-by targets"
  run three "$1" BLOCKED_BY_LIST=50,51,52
  [ "$(sed -n 1,4p "$TMP/egress/call-1/body" 2>/dev/null)" = "$(printf '%s\n' '> Blocked by #50' '> Blocked by #51' '> Blocked by #52' '')" ]
}
check_dedupe_list() {         # 50,50 → one line, one mutation
  run dd "$1" BLOCKED_BY_LIST=50,50
  [ "$(rc dd)" = 0 ] &&
  [ "$(grep -cxF '> Blocked by #50' "$TMP/egress/call-1/body" 2>/dev/null)" = 1 ] &&
  [ "$(gql)" = 1 ]
}
check_already_in_body() {     # the line is already there → nothing to write
  run have "$1" BLOCKED_BY_LIST=50 "ORIGINAL_BODY=$(printf '%s\n' '> Blocked by #50' '' '## Problem')"
  [ "$(rc have)" = 0 ] && [ "$(edits)" = 0 ]
}
check_partly_in_body() {      # one of two is there → only the missing one is added
  run part "$1" BLOCKED_BY_LIST=50,51 "ORIGINAL_BODY=$(printf '%s\n' '> Blocked by #50' '' '## Problem')"
  [ "$(edits)" = 1 ] &&
  body_is "$(printf '%s\n' '> Blocked by #51' '' '> Blocked by #50' '' '## Problem')"
}
check_whole_line_match() {    # `> Blocked by #501` is not `> Blocked by #50`
  run whole "$1" BLOCKED_BY_LIST=50 "ORIGINAL_BODY=$(printf '%s\n' '> Blocked by #501' '' '## Problem')"
  [ "$(edits)" = 1 ] && [ "$(sed -n 1p "$TMP/egress/call-1/body")" = '> Blocked by #50' ]
}
check_stdout_silent() {       # nothing on stdout; the URL the wrapper prints is kept, on stderr
  run q1 "$1" BLOCKED_BY_LIST=50,51
  [ ! -s "$TMP/out.q1" ] && grep -qF 'https://github.com/owner/repo/issues/9' "$TMP/err.q1" || return 1
  run q2 "$1" BLOCKED_BY_LIST=50,51 GH_VIEW_51=fail
  [ ! -s "$TMP/out.q2" ]
}
check_refuses_target() {      # $2 = a --blocked-by value that is not a list of positive integers
  run bad "$1" "BLOCKED_BY_LIST=$2"
  [ "$(rc bad)" = 1 ] && [ ! -s "$TMP/out.bad" ] && [ ! -s "$TMP/gh.log" ] && [ "$(edits)" = 0 ] &&
  grep -q 'blocked-by' "$TMP/err.bad"
}
check_refuses_child() {       # $2 = what arrived as the child number
  run badc "$1" BLOCKED_BY_LIST=50 "CHILD_NUM=$2" "STUB_PARENT_BODY=## Children"
  [ "$(rc badc)" = 1 ] && [ ! -s "$TMP/out.badc" ] && [ ! -s "$TMP/gh.log" ] && [ "$(edits)" = 0 ] &&
  [ -s "$TMP/err.badc" ]
}
check_target_lookup() {       # $2 = fail|empty: #51's node ID cannot be read
  run look "$1" BLOCKED_BY_LIST=50,51,52 "GH_VIEW_51=$2"
  [ "$(rc look)" = 0 ] &&
  grep '⚠' "$TMP/err.look" | grep -q '#51' &&
  ! grep '⚠' "$TMP/err.look" | grep -qE '#5[02]' &&
  [ "$(gql)" = 2 ] &&
  grep -qF -- '-f b=NODE_50' "$TMP/gh.log" && grep -qF -- '-f b=NODE_52' "$TMP/gh.log" &&
  ! grep -qE -- '-f (i|b)=( |$)' "$TMP/gh.log" &&
  [ "$(grep -c '^> Blocked by #5[012]$' "$TMP/egress/call-1/body")" = 3 ]      # Layer 2 is unconditional
}
check_lookup_error_shown() {  # gh's own words for the failed lookup are printed
  run lookerr "$1" BLOCKED_BY_LIST=51 GH_VIEW_51=fail
  grep -qF 'Could not resolve to an Issue with the number of 51' "$TMP/err.lookerr"
}
check_child_lookup() {        # the child's node ID cannot be read → no mutation at all
  run lookc "$1" BLOCKED_BY_LIST=50,51 GH_VIEW_9=fail
  [ "$(rc lookc)" = 0 ] && [ "$(gql)" = 0 ] && grep '⚠' "$TMP/err.lookc" | grep -q '#9' &&
  [ "$(edits)" = 1 ]
}
check_parent_idempotent() {   # already listed → note on stderr, nothing written, stdout empty
  run p1 "$1" BLOCKED_BY_LIST=50 "STUB_PARENT_BODY=$(printf '%s\n' '## Children' '- [ ] #9')"
  [ "$(rc p1)" = 0 ] && [ ! -s "$TMP/out.p1" ] && [ "$(edits)" = 0 ] && grep -q 'already in parent' "$TMP/err.p1"
}
check_parent_entry() {        # not listed → one entry, annotated with the de-duplicated targets
  run p2 "$1" BLOCKED_BY_LIST=50,50,51 "STUB_PARENT_BODY=$(printf '%s\n' '## Children' '- [ ] #8')"
  [ "$(rc p2)" = 0 ] && [ ! -s "$TMP/out.p2" ] && [ "$(edits)" = 1 ] &&
  [ "$(cat "$TMP/egress/call-1/head")" = "edit 100 --repo owner/repo" ] &&
  grep -qxF -- '- [ ] #9 (blocked by #50, #51)' "$TMP/egress/call-1/body"
}

# spec-example: gh-egress-call-sites / a body that could not be read is not written back
check_parent_unreadable() {   # gh cannot read the parent (#833): nothing is written, gh's reason and a line say so
  run p3 "$1" STUB_BODY_FAIL=1
  [ "$(rc p3)" = 1 ] && [ ! -s "$TMP/out.p3" ] && [ "$(edits)" = 0 ] &&
  grep -q 'HTTP 502' "$TMP/err.p3" && grep '✗' "$TMP/err.p3" | grep -q '#100'
}
check_parent_empty_body() {   # a parent that has a title only was read: it gets the entry
  run p4 "$1" STUB_PARENT_BODY=
  [ "$(rc p4)" = 0 ] && [ "$(edits)" = 1 ] && grep -qxF -- '- [ ] #9' "$TMP/egress/call-1/body"
}
check_child_body_now() {      # somebody edited the child after it was created: the edit stays
  run now "$1" BLOCKED_BY_LIST=50 "STUB_CHILD_BODY=$(printf '%s\n' '## Problem' 'text' 'added later')"
  [ "$(rc now)" = 0 ] && [ "$(edits)" = 1 ] &&
  body_is "$(printf '%s\n' '> Blocked by #50' '' '## Problem' 'text' 'added later')"
}
check_child_unreadable() {    # the child cannot be read: no body is written, it is said, and the next layer still runs
  run unread "$1" BLOCKED_BY_LIST=50 STUB_BODY_FAIL=1
  [ "$(rc unread)" = 0 ] && [ ! -s "$TMP/out.unread" ] && [ "$(edits)" = 0 ] && [ "$(gql)" = 1 ] &&
  grep -q 'HTTP 502' "$TMP/err.unread" && grep '⚠' "$TMP/err.unread" | grep -q '#9'
}

# ── A. SKILL.md's handlers ───────────────────────────────────────────────────
echo "A. the handlers in idd-issue/SKILL.md"
GATE="$TMP/gate.sh"; HANDLER="$TMP/handler.sh"; PARENT="$TMP/parent.sh"
snippet blocked-by-gate    "$SKILL" > "$GATE"
snippet blocked-by-handler "$SKILL" > "$HANDLER"
snippet parent-handler     "$SKILL" > "$PARENT"
require "the Gate 3 snippet is found and is only that block"     safe blocked-by-gate "$GATE"
require "the --blocked-by handler is found and is only that block" safe blocked-by-handler "$HANDLER"
require "the --parent handler is found and is only that block"   safe parent-handler "$PARENT"
if [ "$FAIL" -gt 0 ]; then echo "  (snippets not safe to run — stopping)"; print_summary "blocked-by-handler"; exit 1; fi

NEW="$GATE $HANDLER"; NEWP="$GATE $PARENT"
run gate "$GATE" BLOCKED_BY_LIST=50,51
assert_eq "Gate 3: 50,51 → targets and the parent annotation" "50 51|#50, #51" "$(cat "$TMP/vars.gate")"
run gate "$GATE" "BLOCKED_BY_LIST=50, 51 ,50,7"
assert_eq "Gate 3: spaces around commas are dropped, repeats kept once, order kept" "50 51 7|#50, #51, #7" "$(cat "$TMP/vars.gate")"
run gate "$GATE"
assert_eq "Gate 3: no --blocked-by → empty, and it does not refuse" "0:|" "$(rc gate):$(cat "$TMP/vars.gate")"

require "Layer 2 writes real newlines: one line per target, a blank line, the body" check_newlines "$NEW"
require "Layer 2: three targets give three blockquote lines"            check_three_targets "$NEW"
require "a repeated target is written once and linked once"             check_dedupe_list "$NEW"
require "a blockquote line already in the body is not written again"    check_already_in_body "$NEW"
require "…and only the missing target is added"                         check_partly_in_body "$NEW"
require "…comparing whole lines (#50 is not #501)"                      check_whole_line_match "$NEW"
require "the --blocked-by handler writes nothing to stdout"             check_stdout_silent "$NEW"
for v in '-R' '*' '50;51' '5 0' '0' '050' 'abc' '1e3' '50,,51' '50,' ',50' '#50' '../7' '$(id)' '50,-1'; do
  require "--blocked-by '$v' is refused before anything is called" check_refuses_target "$NEW" "$v"
done
for v in '' 'https://github.com/owner/repo/issues/9' '→ #9 already in parent #100 task list, skip (idempotent)' '-9' '09' '9 10'; do
  require "--blocked-by handler refuses child number '$(printf '%s' "$v" | cut -c1-24)'" check_refuses_child "$NEW" "$v"
  require "--parent handler refuses child number '$(printf '%s' "$v" | cut -c1-24)'"     check_refuses_child "$NEWP" "$v"
done
require "a target whose node ID lookup fails is skipped; the others are still linked" check_target_lookup "$NEW" fail
require "…the same when the lookup returns nothing"                     check_target_lookup "$NEW" empty
require "…and gh's own error text is shown"                              check_lookup_error_shown "$NEW"
require "no mutation is sent when the child's node ID cannot be read"   check_child_lookup "$NEW"
require "--parent: an entry that is already there → stderr note, stdout empty" check_parent_idempotent "$NEWP"
require "--parent: new entry carries the de-duplicated targets; stdout empty"  check_parent_entry "$NEWP"
require "--parent: a parent that cannot be read is not written"         check_parent_unreadable "$NEWP"
require "--parent: a parent with an empty body gets the entry"         check_parent_empty_body "$NEWP"
require "--blocked-by: an edit made after the creation stays"          check_child_body_now "$NEW"
require "--blocked-by: a child that cannot be read is not written, and the run goes on" check_child_unreadable "$NEW"

# ── B. Positive controls: the old handlers fail the same checks ──────────────
echo "B. the old handlers do not pass"
OLD="$TMP/old-handler.sh"; OLDP="$TMP/old-parent.sh"
cat > "$OLD" <<'OLDH'
BLOCKED_BLOCKQUOTE=""
for M in $(echo "$BLOCKED_BY_LIST" | tr ',' '\n'); do
  BLOCKED_BLOCKQUOTE="${BLOCKED_BLOCKQUOTE}> Blocked by #${M}\n"
done
NEW_CHILD_BODY="${BLOCKED_BLOCKQUOTE}\n${ORIGINAL_BODY}"
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$CHILD_NUM" --repo "$GITHUB_REPO" --body "$NEW_CHILD_BODY" --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}
CHILD_NODE_ID=$(gh issue view "$CHILD_NUM" --repo "$GITHUB_REPO" --json id --jq '.id')
for M in $(echo "$BLOCKED_BY_LIST" | tr ',' '\n'); do
  M_NODE_ID=$(gh issue view "$M" --repo "$GITHUB_REPO" --json id --jq '.id')
  GQL_OUT=$(gh api graphql -f query='mutation($i:ID!,$b:ID!){addBlockedBy(input:{issueId:$i,blockingIssueId:$b}){issue{number}}}' -f i="$CHILD_NODE_ID" -f b="$M_NODE_ID" 2>&1) || true
done
OLDH
cat > "$OLDP" <<'OLDP'
BLOCKED_BY_LIST_FORMATTED=$(printf '%s' "$BLOCKED_BY_LIST" | sed 's/[^,][^,]*/#&/g; s/,/, /g')
PARENT_BODY=$(gh issue view "$PARENT_NUM" --repo "$GITHUB_REPO" --json body --jq '.body')
if echo "$PARENT_BODY" | grep -qE "^- \[[ x]\] #${CHILD_NUM}\b"; then
  echo "→ #${CHILD_NUM} already in parent #${PARENT_NUM} task list, skip (idempotent)"
else
  ENTRY="- [ ] #${CHILD_NUM}"
  if [[ -n "$BLOCKED_BY_LIST" ]]; then
    ENTRY="${ENTRY} (blocked by ${BLOCKED_BY_LIST_FORMATTED})"
  fi
  NEW_BODY=$(append_to_task_list "$PARENT_BODY" "$ENTRY")
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$PARENT_NUM" --repo "$GITHUB_REPO" --body "$NEW_BODY" --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}
fi
OLDP
refute "old: literal \\n instead of newlines"                 check_newlines "$OLD"
refute "old: three targets are not three lines"              check_three_targets "$OLD"
refute "old: a repeated target is written twice"             check_dedupe_list "$OLD"
refute "old: an existing blockquote line is written again"   check_already_in_body "$OLD"
refute "old: the wrapper's URL lands on stdout"              check_stdout_silent "$OLD"
refute "old: '-R' is not refused"                            check_refuses_target "$OLD" '-R'
refute "old: '*' is not refused"                             check_refuses_target "$OLD" '*'
refute "old: a URL as the child number is not refused"       check_refuses_child "$OLD" 'https://github.com/owner/repo/issues/9'
refute "old: a failed node ID lookup still sends a mutation" check_target_lookup "$OLD" fail
refute "old: an empty node ID still sends a mutation"        check_target_lookup "$OLD" empty
refute "old: a missing child node ID still sends mutations"  check_child_lookup "$OLD"
refute "old --parent: the idempotent note is on stdout"      check_parent_idempotent "$OLDP"
refute "old --parent: duplicated targets, URL on stdout"     check_parent_entry "$OLDP"
refute "old --parent: a parent that cannot be read is overwritten" check_parent_unreadable "$OLDP"
refute "old: a later edit of the child is overwritten"        check_child_body_now "$OLD"
refute "old: a child that cannot be read is overwritten"      check_child_unreadable "$OLD"
refute "old --parent: a URL as the child number is not refused" check_refuses_child "$OLDP" 'https://github.com/owner/repo/issues/9'

# ── C. The guard, and the reference doc ──────────────────────────────────────
echo "C. the shape guard and bundle-flags.md"
printf '%s\n' 'echo hi' '```' 'prose' > "$TMP/bad1.sh"
{ echo 'M=1'; seq 1 90; } > "$TMP/bad2.sh"
printf '%s\n' 'M=1' 'rm -rf "$HOME/x"' > "$TMP/bad3.sh"
: > "$TMP/bad4.sh"
refute "a cut that crosses a code fence is not run"   safe blocked-by-handler "$TMP/bad1.sh"
refute "a cut that runs on is not run"                safe blocked-by-handler "$TMP/bad2.sh"
refute "a cut with a command the handler never uses is not run" safe blocked-by-handler "$TMP/bad3.sh"
refute "an empty cut is not run"                      safe blocked-by-handler "$TMP/bad4.sh"
refute "a marker that is not in SKILL.md is not run"  safe no-such-marker "$HANDLER"

# bundle-mode ordered gives each child its own --blocked-by: the handler refuses the result of another list, or of none
run nogate "$HANDLER" BLOCKED_BY_LIST=50
assert_eq "the handler without Gate 3 for its list: refused, nothing written" "1|0|0" "$(rc nogate)|$(edits)|$(gql)"
printf 'BLOCKED_BY_LIST=51\n' > "$TMP/next-child.sh"
run stale "$GATE $TMP/next-child.sh $HANDLER" BLOCKED_BY_LIST=50
assert_eq "the handler with the result of another child: refused, nothing written" "1|0|0" "$(rc stale)|$(edits)|$(gql)"
run again "$GATE $TMP/next-child.sh $GATE $HANDLER" BLOCKED_BY_LIST=50
assert_eq "Gate 3 run again for this child: its own target is written" "0|> Blocked by #51" "$(rc again)|$(head -1 "$TMP/egress/call-1/body" 2>/dev/null)"
assert_grep "the bundle loop says that Gate 3 runs for each child" '每個 child 先以自己的 --blocked-by 重跑 Pre-flight 的 Gate 3' "$(cat "$SKILL")"

ROW=$(grep -F '列出重複目標' "$REFDOC")
assert_eq "bundle-flags.md has one Idempotency row for repeated targets" 1 "$(printf '%s\n' "$ROW" | grep -c .)"
refute_grep "…and it no longer says Layer 2 does not de-duplicate" '不去重' "$ROW"
assert_grep "…it says the list is de-duplicated" '去重' "$ROW"

print_summary "blocked-by-handler"
exit $?
