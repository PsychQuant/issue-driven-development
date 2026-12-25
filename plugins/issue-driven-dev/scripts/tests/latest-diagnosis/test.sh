#!/usr/bin/env bash
# Test: scripts/latest-diagnosis.py — the one selector of "the latest trusted Diagnosis" (#458, #444).
#
# #458: a comment headed `## Diagnosis Decisions (Step 4 confirmation)`, posted after the Diagnosis, was taken for
#       it by the prefix match every reader carried, and the gate answered complexity-missing.
# #444: on a repository where the person running the pipeline has no write access (a fork workflow) their own
#       Diagnosis has author_association NONE and was dropped.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
HELPER="$PLUGIN/scripts/latest-diagnosis.py"
. "$PLUGIN/scripts/lib/assert-helpers.sh"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
STUB="$WORK/bin"; mkdir -p "$STUB"
# A gh that answers only `gh api user --jq .login`, from $ME_LOGIN; $ME_FAIL=1 makes it fail. Each call is logged.
cat > "$STUB/gh" <<'GH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
[ "${ME_FAIL:-}" = 1 ] && { echo "gh: HTTP 401" >&2; exit 1; }
[ "$1 $2" = "api user" ] && { printf '%s\n' "${ME_LOGIN:-}"; exit 0; }
echo "unexpected gh $*" >&2; exit 1
GH
chmod +x "$STUB/gh"
export GH_LOG="$WORK/gh.log"; : > "$GH_LOG"

# pick <json> [env…] → stdout of the helper in $OUT, its exit code in $RC, its stderr in $WORK/err
pick() { local json="$1"; shift
  OUT=$(printf '%s' "$json" | env PATH="$STUB:$PATH" "$@" python3 "$HELPER" 2>"$WORK/err"); RC=$?; }
c() { printf '{"author_association":"%s","login":"%s","body":"%s"}' "$1" "$2" "$3"; }   # $3 is JSON-escaped text

# spec-example: actionability-gate / which headings make a comment a Diagnosis
echo "latest-diagnosis: the heading (#458)"
D='## Diagnosis\n\n### Complexity\nSimple'
pick "[$(c OWNER me "$D")]"
assert_exit "a Diagnosis is found: exit 0" 0 "$RC"
assert_grep "…and its body is printed" '### Complexity' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '## Diagnosis Decisions (Step 4 confirmation)\n\ndecided')]"
assert_grep "a later '## Diagnosis Decisions' comment is not the Diagnosis" '### Complexity' "$OUT"
refute_grep "…its text is not printed" 'decided' "$OUT"
for h in '## Diagnosis Update' '## Diagnosis-readiness gate' '## Diagnosis: Issue 7' '## Diagnosisx' '## Diagnosis of my own setup'; do
  pick "[$(c OWNER me "$D"),$(c OWNER me "$h\n\nother")]"
  refute_grep "'$h' is not a Diagnosis heading" 'other' "$OUT"
done
pick "[$(c OWNER me "$D"),$(c OWNER me '## Diagnosis  \t\n\n### Complexity\nPlan')]"
assert_grep "trailing blanks after the heading are allowed" 'Plan' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '## Diagnosis\r\n\r\n### Complexity\r\nPlan')]"
assert_grep "a CRLF body is read" 'Plan' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '   ## Diagnosis\n\n### Complexity\nPlan')]"
assert_grep "up to three leading blanks are a heading (CommonMark)" 'Plan' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '    ## Diagnosis\n\nfour blanks')]"
refute_grep "four leading blanks are a code block, not a heading" 'four blanks' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '> ## Diagnosis\n\nquoted')]"
refute_grep "a quoted heading is not a heading" 'quoted' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me 'Intro line\n\n## Diagnosis\n\n### Complexity\nPlan')]"
assert_grep "the heading need not be the first line" 'Plan' "$OUT"
# Kept from before #458: a parenthesised note after the heading (the close stage has a test on it).
pick "[$(c OWNER me "$D"),$(c OWNER me '## Diagnosis (re-run after clarification)\n\n### Complexity\nPlan')]"
assert_grep "a parenthesised note after the heading still counts" 'Plan' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '## Diagnosis（重跑）\n\n### Complexity\nPlan')]"
assert_grep "…also with a full-width parenthesis" 'Plan' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '## Diagnosis (run 2 (after #7)) \n\n### Complexity\nPlan')]"
assert_grep "…also with a pair of parentheses inside it, and blanks after it" 'Plan' "$OUT"
for h in '## Diagnosis (draft' '## Diagnosis (Step 4) Decisions' '## Diagnosis (Step 4) Decisions (final)' '## Diagnosis（草稿' '## Diagnosis (a) (b)'; do
  pick "[$(c OWNER me "$D"),$(c OWNER me "$h\n\nother")]"
  refute_grep "'$h' is not a Diagnosis heading: the note is closed and ends the line" 'other' "$OUT"
done
# spec-example: actionability-gate / a Diagnosis heading in a code block
echo "latest-diagnosis: a heading in a code block (#819)"
for f in '```' '~~~' '````' '   ```md'; do
  e="${f##* }"; e="${e%md}"
  pick "[$(c OWNER me "$D"),$(c OWNER me "Write it like this:\n\n$f\n## Diagnosis\n\n### Type\nexample\n$e\n\nthanks")]"
  assert_grep "an example inside '$f' does not replace the Diagnosis" '### Complexity' "$OUT"
  refute_grep "…and is not read" 'example' "$OUT"
done
pick "[$(c OWNER me "$D"),$(c OWNER me '````\n```\n## Diagnosis\nexample\n````')]"
refute_grep "a shorter fence inside does not end the block" 'example' "$OUT"
# spec-example: actionability-gate / a fence in a list item
for item in '- ' '* ' '1. ' '- - '; do
  pad="$(printf '%*s' "${#item}" '')"
  pick "[$(c OWNER me "$D"),$(c OWNER me "Like this:\n\n$item\`\`\`markdown\n$pad## Diagnosis\n\n$pad### Type\n${pad}example\n$pad\`\`\`")]"
  refute_grep "a fence opened on the line of a list marker ('$item') hides the heading" 'example' "$OUT"
done
pick "[$(c OWNER me "$D"),$(c OWNER me '- ```\n  code\n  ```\n\n## Diagnosis\n\n### Complexity\nPlan')]"
assert_grep "a heading after such a block is the Diagnosis" 'Plan' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '- ```\n  never closed\n\n## Diagnosis\n\n### Complexity\nPlan')]"
assert_grep "…also when the fence was not closed: it ends with the list item" 'Plan' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '```\ncode\n```\n\n## Diagnosis\n\n### Complexity\nPlan')]"
assert_grep "a heading after a closed block is the Diagnosis" 'Plan' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '```x``` is inline\n\n## Diagnosis\n\n### Complexity\nPlan')]"
assert_grep "a line that starts with inline backticks opens no block" 'Plan' "$OUT"
pick "[$(c OWNER me "$D"),$(c OWNER me '> **Edit 2026-12-01**: r\n\n---\n\n## Diagnosis\n\n### Complexity\nPlan\n\n```\ncode\n```')]"
assert_grep "a Diagnosis under a prepended note is read as before" 'Plan' "$OUT"
pick "[$(c OWNER me 'no heading here')]"
assert_exit "no Diagnosis: exit 0" 0 "$RC"
assert_eq "…and nothing printed" "" "$OUT"

# spec-example: actionability-gate / whose Diagnosis counts
echo "latest-diagnosis: whose Diagnosis counts (#444)"
: > "$GH_LOG"
for a in OWNER MEMBER COLLABORATOR; do
  pick "[$(c "$a" someone "$D")]"
  assert_grep "$a is trusted" '### Complexity' "$OUT"
done
assert_eq "no login lookup when every Diagnosis author can write" "" "$(cat "$GH_LOG")"
pick "[$(c OWNER me "$D"),$(c NONE stranger '## Diagnosis\n\n### Type\nmeeting')]" ME_LOGIN=me
refute_grep "an outside account's Diagnosis is not used" 'meeting' "$OUT"
assert_grep "…the trusted one before it is" '### Complexity' "$OUT"
assert_eq "…and nothing is written to stderr (the callers print only their own lines)" "" "$(cat "$WORK/err")"
pick "[$(c NONE me "$D")]" ME_LOGIN=me
assert_grep "the account running the pipeline is trusted for its own Diagnosis" '### Complexity' "$OUT"
pick "[$(c CONTRIBUTOR Me "$D")]" ME_LOGIN=me
assert_grep "…logins compare without letter case" '### Complexity' "$OUT"
pick "[$(c NONE me "$D")]" ME_FAIL=1
assert_exit "a failed login lookup does not fail the read" 0 "$RC"
assert_eq "…it leaves the comment untrusted" "" "$OUT"
pick "[$(c NONE me "$D")]" ME_LOGIN=
assert_eq "an empty login matches nobody" "" "$OUT"
pick '[{"author_association":"NONE","body":"## Diagnosis\n\nx"}]' ME_LOGIN=
assert_eq "…not even a comment without a login" "" "$OUT"
: > "$GH_LOG"
OUT=$(printf '%s' "[$(c NONE me "$D")]" | env PATH="$STUB:$PATH" ME_LOGIN=other python3 "$HELPER" --operator me 2>/dev/null)
assert_grep "--operator names the account without a lookup" '### Complexity' "$OUT"
assert_eq "…gh is not called" "" "$(cat "$GH_LOG")"

echo "latest-diagnosis: input shapes"
pick "[$(c OWNER me '## Diagnosis\n\nfirst')]"$'\n'"[$(c OWNER me '## Diagnosis\n\nsecond')]"
assert_grep "pages (one array per page) are read in order; the newest wins" 'second' "$OUT"
pick '[{"authorAssociation":"MEMBER","author":{"login":"x"},"body":"## Diagnosis\n\ngraphql shape"}]'
assert_grep "the porcelain field names are read too" 'graphql shape' "$OUT"
pick '[{"author_association":"OWNER","user":{"login":"x"},"body":"## Diagnosis\n\nrest shape"}]'
assert_grep "the raw REST comment is read too" 'rest shape' "$OUT"
pick ''
assert_exit "empty input reads as no comments" 0 "$RC"
pick '[]'
assert_exit "an empty page is fine" 0 "$RC"
pick '{"message":"Not Found"}'
assert_exit "an object instead of a page: exit 3" 3 "$RC"
assert_eq "…nothing on stdout" "" "$OUT"
pick '[{"author_association":"OWNER","body":"## Diagnosis"}] trailing'
assert_exit "text that is not JSON: exit 3" 3 "$RC"
pick '["## Diagnosis"]'
assert_exit "an entry that is not a comment object: exit 3" 3 "$RC"
pick "[$(c OWNER me "$D")]"; python3 "$HELPER" --bogus </dev/null >/dev/null 2>&1
assert_exit "an unknown option: exit 2" 2 "$?"

echo "latest-diagnosis: every reader goes through the helper"
SK="$PLUGIN/skills"
count() { grep -c -F -- 'python3 "${CLAUDE_PLUGIN_ROOT}/'"$1"'"' "$2"; }   # the call, not a mention in a note
# the gate of idd-implement, idd-plan, idd-all and idd-list is one script (#370); that they call it: actionability-gate-script/
assert_eq "the gate script calls the helper, in one place" 1 "$(grep -c -F 'python3 "$HERE/latest-diagnosis.py"' "$PLUGIN/scripts/actionability-gate.sh")"
assert_eq "idd-plan: the link of the Brainstorm line (#443) calls the helper" 1 "$(count 'scripts/latest-diagnosis.py' "$SK/idd-plan/SKILL.md")"
assert_eq "idd-close: the type read calls the helper" 1 "$(count 'scripts/latest-diagnosis.py' "$SK/idd-close/SKILL.md")"
assert_eq "idd-all: the branch setup and the guard of a run without a branch (#662), Step 3b.1, the unwind and the three type guards call the helper" 7 "$(count 'scripts/latest-diagnosis.py' "$SK/idd-all/SKILL.md")"
for f in "$SK"/*/SKILL.md; do
  n="$(basename "$(dirname "$f")")"
  refute_output_grep "$n: no private prefix match on the Diagnosis heading (startswith)" 'startswith("## Diagnosis")' "$f"
  refute_output_grep "$n: no private prefix match on the Diagnosis heading (regex)" '(?m)^## Diagnosis' "$f"
done
assert_output_grep "the reference names the helper" 'which comment is the Diagnosis in `scripts/latest-diagnosis.py`' "$PLUGIN/references/actionability-gate.md"
assert_output_grep "check-diagnosis-readiness takes the heading rule from the shared module" 'diagnosis.is_diagnosis' "$PLUGIN/scripts/check-diagnosis-readiness.sh"
refute_output_grep "…and carries no pattern of its own" 'test("(?m)' "$PLUGIN/scripts/check-diagnosis-readiness.sh"

# spec-example: actionability-gate / the close stage picks the comment the route picked
echo "latest-diagnosis: the close stage picks the comment the route picked (#458, #444)"
# The comments in the shape ghread.issue_comments gives (`assoc`), read by ghread.latest_diagnosis.
stage() { local json="$1"; shift
  OUT=$(printf '%s' "$json" | env PATH="$STUB:$PATH" "$@" python3 -c 'import json, sys
sys.path.insert(0, sys.argv[1])
import ghread
cs = json.load(sys.stdin)
for c in cs:
    c["assoc"] = c.pop("author_association")
print(ghread.latest_diagnosis(cs)); ghread.latest_diagnosis(cs)' "$PLUGIN/scripts/lib" 2>"$WORK/err"); RC=$?; }
OLD='## Diagnosis\n\n### Complexity\nPlan'
both() {   # what, comments JSON, text of the Diagnosis that both must print (empty: none), env…
  local what="$1" json="$2" want="$3" a; shift 3
  pick "$json" "$@"; a="$OUT"; stage "$json" "$@"
  assert_exit "$what: the close stage reads it" 0 "$RC"
  assert_eq "$what: route and close stage agree" "$a" "$OUT"
  if [ -n "$want" ]; then assert_grep "$what: the expected one" "$want" "$OUT"; else assert_eq "$what: none" "" "$OUT"; fi
}
both "the operator's own Diagnosis on a repository they cannot write to" "[$(c OWNER boss "$OLD"),$(c NONE me "$D")]" Simple ME_LOGIN=me
both "another account's Diagnosis" "[$(c OWNER boss "$OLD"),$(c NONE stranger "$D")]" Plan ME_LOGIN=me
both "the login lookup fails" "[$(c NONE me "$D")]" "" ME_FAIL=1
both "a later '## Diagnosis (Step 4) Decisions'" "[$(c OWNER me "$D"),$(c OWNER me '## Diagnosis (Step 4) Decisions\n\nx')]" Simple
: > "$GH_LOG"; stage "[$(c NONE me "$D")]" ME_LOGIN=me
assert_eq "the close stage asks for the login once per process" 1 "$(grep -c . "$GH_LOG")"
: > "$GH_LOG"; stage "[$(c OWNER me "$D")]" ME_LOGIN=me
assert_eq "…and not at all when every Diagnosis author can write" "" "$(cat "$GH_LOG")"

print_summary
