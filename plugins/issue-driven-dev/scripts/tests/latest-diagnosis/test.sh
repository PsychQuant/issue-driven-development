#!/usr/bin/env bash
# Test: scripts/latest-diagnosis.py — the one selector of "the latest trusted Diagnosis" (#458, #444).
#
# #458: a comment headed `## Diagnosis Decisions (Step 4 confirmation)`, posted after the Diagnosis, was taken for
#       it by the prefix match every reader carried, and the gate answered complexity-missing.
# #444: on a repository where the person running the pipeline has no write access (a fork workflow) their own
#       Diagnosis has author_association NONE and was dropped.
# #1029: a member of an organisation, or an invited collaborator, can have read access only. A Diagnosis by such an
#       account replaced the one before it: the association does not say whether an account can write.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
HELPER="$PLUGIN/scripts/latest-diagnosis.py"
. "$PLUGIN/scripts/lib/assert-helpers.sh"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
STUB="$WORK/bin"; mkdir -p "$STUB"
# A gh that answers `gh api user --jq .login` from $ME_LOGIN ($ME_FAIL=1 makes it fail), and the permission of an account
# on o/r from $PERM, a list like `alice=write bob=read carol=404` (#1029). Each call is logged.
cat > "$STUB/gh" <<'GH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
[ "${ME_FAIL:-}" = 1 ] && { echo "gh: HTTP 401" >&2; exit 1; }
[ "$1 $2" = "api user" ] && { printf '%s\n' "${ME_LOGIN:-}"; exit 0; }
case "$1 $2" in "api repos/o/r/collaborators/"*/permission)
  who="${2#*/collaborators/}"; who="${who%/permission}"; said=""
  for p in ${PERM:-}; do [ "${p%%=*}" != "$who" ] || said="${p#*=}"; done
  case "$said" in
    admin|write|read|none) printf '{"permission":"%s","role_name":"%s"}\n' "$said" "$said"; exit 0 ;;
    maintain) echo '{"permission":"write","role_name":"maintain"}'; exit 0 ;;   # the two roles `permission` has no word for
    triage) echo '{"permission":"read","role_name":"triage"}'; exit 0 ;;
    403) echo "gh: Must have push access to view collaborator permission. (HTTP 403)" >&2; exit 1 ;;
    limit) echo "gh: API rate limit exceeded for user ID 1. (HTTP 403)" >&2; exit 1 ;;
    404) echo "gh: $who is not a user (HTTP 404)" >&2; exit 1 ;;
    502) echo "gh: HTTP 502" >&2; exit 1 ;;
  esac ;;
esac
echo "unexpected gh $*" >&2; exit 1
GH
chmod +x "$STUB/gh"
export GH_LOG="$WORK/gh.log"; : > "$GH_LOG"

# pick <json> [env…] → stdout of the helper in $OUT, its exit code in $RC, its stderr in $WORK/err
pick() { local json="$1"; shift
  OUT=$(printf '%s' "$json" | env PATH="$STUB:$PATH" "$@" python3 "$HELPER" --repo o/r 2>"$WORK/err"); RC=$?; }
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

# spectra-scenario: actionability-gate / an outside account posts a Diagnosis after the trusted one / whose Diagnosis counts
echo "latest-diagnosis: whose Diagnosis counts (#444, #1029)"
: > "$GH_LOG"
pick "[$(c OWNER someone "$D")]"
assert_grep "OWNER is trusted" '### Complexity' "$OUT"
assert_eq "GitHub is not asked about an OWNER" "" "$(cat "$GH_LOG")"
OLD='## Diagnosis\n\n### Complexity\nPlan'   # by the owner; $D says Simple
tier() { printf '%s\n' "$OUT" | sed -n '/^### Complexity/{n;p;}'; }
for a in MEMBER COLLABORATOR; do
  for p in write maintain admin; do
    pick "[$(c OWNER boss "$OLD"),$(c "$a" alice "$D")]" ME_LOGIN=me PERM="alice=$p"
    assert_eq "$a whose permission is $p: trusted" "0 Simple" "$RC $(tier)"
  done
  for p in read triage none 404; do
    pick "[$(c OWNER boss "$OLD"),$(c "$a" alice "$D")]" ME_LOGIN=me PERM="alice=$p"
    assert_eq "$a who cannot write ($p): the owner's Diagnosis before it stays the latest" "0 Plan" "$RC $(tier)"
    assert_eq "… with nothing on stderr" "" "$(cat "$WORK/err")"
  done
  pick "[$(c OWNER boss "$OLD"),$(c "$a" alice "$D")]" ME_LOGIN=me PERM="alice=403"
  assert_eq "$a, and this account may not ask GitHub (403): the association decides" "0 Simple" "$RC $(tier)"
  for p in limit 502; do
    pick "[$(c OWNER boss "$OLD"),$(c "$a" alice "$D")]" ME_LOGIN=me PERM="alice=$p"
    assert_eq "$a, and the permission cannot be read ($p): exit 3, not the Diagnosis before it" "3 " "$RC $OUT"
    assert_grep "… and stderr names the account" "latest-diagnosis: could not read the permission of alice" "$(cat "$WORK/err")"
  done
done
pick "[$(c MEMBER alice "$D")]" ME_LOGIN=me PERM="alice=read"
assert_eq "only a member who can read posted one: there is no Diagnosis" "0 " "$RC $OUT"
: > "$GH_LOG"
pick "[$(c OWNER boss "$OLD"),$(c MEMBER Me "$D")]" ME_LOGIN=me PERM="Me=read"
assert_eq "the account running the pipeline is trusted whatever its permission is" "0 Simple" "$RC $(tier)"
assert_eq "… which is not asked" "api user --jq .login" "$(cat "$GH_LOG")"
pick "[$(c OWNER boss "$OLD"),$(c MEMBER alice "$D")]" ME_FAIL=1 PERM="alice=write"
assert_eq "the login cannot be read: the permission decides" "0 Simple" "$RC $(tier)"
: > "$GH_LOG"
pick "[$(c OWNER boss "$OLD"),{\"author_association\":\"MEMBER\",\"body\":\"$D\"},$(c MEMBER '../../x' "$D")]" ME_LOGIN=me
assert_eq "a comment without a login, and one whose login is none: not trusted" "0 Plan" "$RC $(tier)"
assert_eq "… and no permission is asked for" 0 "$(grep -c collaborators "$GH_LOG")"
OUT=$(printf '%s' "[$(c OWNER boss "$OLD"),$(c MEMBER alice "$D")]" | env PATH="$STUB:$PATH" PERM="alice=read" python3 "$HELPER" 2>/dev/null)
assert_eq "without --repo there is nobody to ask: the association decides" Simple "$(tier)"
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
OUT=$(printf '%s' "[$(c NONE me "$D")]" | env PATH="$STUB:$PATH" ME_LOGIN=other python3 "$HELPER" --repo o/r --operator me 2>/dev/null)
assert_grep "--operator names the account without a lookup" '### Complexity' "$OUT"
assert_eq "…gh is not called" "" "$(cat "$GH_LOG")"

# spectra-scenario: actionability-gate / a member who can only read posts a Diagnosis after the trusted one / what is asked of GitHub
echo "latest-diagnosis: what is asked of GitHub (#1029)"
asked() { sed -E 's#^api user .*#user#; s#^api repos/o/r/collaborators/(.*)/permission$#\1#' "$GH_LOG" | tr '\n' ' ' | sed 's/ $//'; }
: > "$GH_LOG"; pick "[$(c OWNER boss "$D"),$(c MEMBER bob "$OLD"),$(c MEMBER alice "$OLD"),$(c MEMBER alice "$OLD")]" ME_LOGIN=me PERM="alice=read bob=read"
assert_eq "from the newest back: the login once, each account once" "Simple|user alice bob" "$(tier)|$(asked)"
: > "$GH_LOG"; pick "[$(c MEMBER alice "$OLD"),$(c NONE stranger "$OLD"),$(c OWNER boss "$D")]" ME_LOGIN=me PERM="alice=read"
assert_eq "nobody is asked about the authors of older ones" "Simple|" "$(tier)|$(asked)"
: > "$GH_LOG"; pick "[$(c OWNER boss "$D"),$(c MEMBER alice 'just a remark')]" ME_LOGIN=me PERM="alice=read"
assert_eq "nor about the author of a comment that is no Diagnosis" "Simple|" "$(tier)|$(asked)"
kept() { OUT=$(printf '%s' "$1" | env PATH="$STUB:$PATH" ME_LOGIN=me PERM="alice=write bob=502" python3 "$HELPER" --repo o/r --answers "$WORK/answers" 2>"$WORK/err"); RC=$?; }
: > "$GH_LOG"; : > "$WORK/answers"
for n in 1 2 3; do kept "[$(c MEMBER alice "$D")]"; assert_eq "--answers, call $n: trusted" "0 Simple" "$RC $(tier)"; done
assert_eq "… three calls share the answers about one account" "user alice" "$(asked)"
: > "$GH_LOG"; kept "[$(c MEMBER bob "$D")]"; kept "[$(c MEMBER bob "$D")]"
assert_eq "… a read that failed is no answer: it is asked again" "3|bob bob" "$RC|$(asked)"
echo '[1]' > "$WORK/answers"; kept "[$(c MEMBER alice "$D")]"
assert_eq "… a file that holds something else: exit 3" "3 " "$RC $OUT"
python3 "$HELPER" --repo 'o/r/issues' </dev/null >/dev/null 2>&1; assert_exit "--repo that is not owner/name: exit 2" 2 "$?"
python3 "$HELPER" --repo '' </dev/null >/dev/null 2>&1; assert_exit "… also an empty one: exit 2" 2 "$?"

echo "latest-diagnosis: input shapes"
pick "[$(c OWNER me '## Diagnosis\n\nfirst')]"$'\n'"[$(c OWNER me '## Diagnosis\n\nsecond')]"
assert_grep "pages (one array per page) are read in order; the newest wins" 'second' "$OUT"
pick '[{"authorAssociation":"MEMBER","author":{"login":"x"},"body":"## Diagnosis\n\ngraphql shape"}]' PERM=x=write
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
# #1029: a call without the repository goes by the association alone, and says nothing
calls() { grep -rnE --include='*.md' --include='*.sh' --include='*.py' 'latest-diagnosis\.py"' "$SK" "$PLUGIN/references" "$PLUGIN/scripts" | grep -v '/scripts/tests/'; }
assert_eq "no call of the helper is without --repo" "" "$(calls | grep -vE 'latest-diagnosis\.py" --repo "\$[A-Z_]+"')"
assert_true "… and the calls were found ($(calls | wc -l | tr -d ' '))" "[ $(calls | wc -l) -ge 12 ]"
cat > "$WORK/readers.py" <<'PY'
import ast, glob, os, sys
# function → how many arguments a call has when it names the repository, or what asks GitHub about it
NEED = {"latest_diagnosis": 2, "premise": 2, "check_premise": 2, "check_meeting": 2, "newest_diagnosis": 3, "window": 3,
        "gate_groups": 3, "latest": 3, "newest": 3}
seen = set()
for path in sorted(glob.glob(sys.argv[1] + "/*.py") + glob.glob(sys.argv[1] + "/lib/*.py")):
    for node in ast.walk(ast.parse(open(path, encoding="utf-8").read())):
        if not isinstance(node, ast.Call):
            continue
        what, of = getattr(node.func, "attr", getattr(node.func, "id", "")), getattr(getattr(node.func, "value", None), "id", "")
        if what not in NEED or what in ("latest", "newest") and of != "diagnosis" and not path.endswith("/diagnosis.py") \
                or what == "newest_diagnosis" and of != "intent":   # diagnosis-resume.py has one of its own, which takes the repository
            continue
        seen.add(what)
        if len(node.args) + len(node.keywords) < NEED[what]:
            print("%s: %s" % (os.path.basename(path), what))
for what in sorted(set(NEED) - seen):
    print("no call of", what)
PY
assert_eq "no Python reader of the Diagnosis is without the repository" "" "$(python3 -B "$WORK/readers.py" "$PLUGIN/scripts")"
for f in "$SK"/*/SKILL.md; do
  n="$(basename "$(dirname "$f")")"
  refute_output_grep "$n: no private prefix match on the Diagnosis heading (startswith)" 'startswith("## Diagnosis")' "$f"
  refute_output_grep "$n: no private prefix match on the Diagnosis heading (regex)" '(?m)^## Diagnosis' "$f"
done
assert_output_grep "the reference names the helper" 'which comment is the Diagnosis in `scripts/latest-diagnosis.py`' "$PLUGIN/references/actionability-gate.md"
assert_output_grep "check-diagnosis-readiness takes the heading rule from the shared module" 'diagnosis.is_diagnosis' "$PLUGIN/scripts/check-diagnosis-readiness.sh"
refute_output_grep "…and carries no pattern of its own" 'test("(?m)' "$PLUGIN/scripts/check-diagnosis-readiness.sh"

# spectra-scenario: actionability-gate / an outside account posts a Diagnosis after the trusted one / the close stage picks the comment the route picked
echo "latest-diagnosis: the close stage picks the comment the route picked (#458, #444, #1029)"
# The comments in the shape ghread.issue_comments gives (`assoc`), read by ghread.latest_diagnosis.
stage() { local json="$1"; shift
  OUT=$(printf '%s' "$json" | env PATH="$STUB:$PATH" "$@" python3 -B -c 'import json, sys
sys.path.insert(0, sys.argv[1])
import ghread
cs = json.load(sys.stdin)
for c in cs:
    c["assoc"] = c.pop("author_association")
try:
    print(ghread.latest_diagnosis(cs, "o/r")); ghread.latest_diagnosis(cs, "o/r")
except ghread.Unread as why:
    sys.exit("%s" % why)' "$PLUGIN/scripts/lib" 2>"$WORK/err"); RC=$?; }
both() {   # what, comments JSON, text of the Diagnosis that both must print (empty: none), env…
  local what="$1" json="$2" want="$3" a; shift 3
  pick "$json" "$@"; a="$OUT"; stage "$json" "$@"
  assert_exit "$what: the close stage reads it" 0 "$RC"
  assert_eq "$what: route and close stage agree" "$a" "$OUT"
  if [ -n "$want" ]; then assert_grep "$what: the expected one" "$want" "$OUT"; else assert_eq "$what: none" "" "$OUT"; fi
}
both "the operator's own Diagnosis on a repository they cannot write to" "[$(c OWNER boss "$OLD"),$(c NONE me "$D")]" Simple ME_LOGIN=me
both "another account's Diagnosis" "[$(c OWNER boss "$OLD"),$(c NONE stranger "$D")]" Plan ME_LOGIN=me
both "a member's who can only read" "[$(c OWNER boss "$OLD"),$(c MEMBER alice "$D")]" Plan ME_LOGIN=me PERM=alice=read
both "a member's who can write" "[$(c OWNER boss "$OLD"),$(c MEMBER alice "$D")]" Simple ME_LOGIN=me PERM=alice=write
both "a collaborator's, and this account may not ask" "[$(c OWNER boss "$OLD"),$(c COLLABORATOR alice "$D")]" Simple ME_LOGIN=me PERM=alice=403
both "the login lookup fails" "[$(c NONE me "$D")]" "" ME_FAIL=1
both "a later '## Diagnosis (Step 4) Decisions'" "[$(c OWNER me "$D"),$(c OWNER me '## Diagnosis (Step 4) Decisions\n\nx')]" Simple
stage "[$(c OWNER boss "$OLD"),$(c MEMBER alice "$D")]" ME_LOGIN=me PERM=alice=502
assert_eq "the permission cannot be read: the close stage stops, as the route does" "1 " "$RC $OUT"
assert_grep "… and says what was not read" "could not read the permission of alice" "$(cat "$WORK/err")"
: > "$GH_LOG"; stage "[$(c NONE me "$D")]" ME_LOGIN=me
assert_eq "the close stage asks for the login once per process" 1 "$(grep -c . "$GH_LOG")"
for p in write read 403 404; do
  : > "$GH_LOG"; stage "[$(c OWNER boss "$OLD"),$(c MEMBER alice "$D")]" ME_LOGIN=me PERM="alice=$p"
  assert_eq "… and for a permission once, also when the answer is $p" "user alice" "$(asked)"
done
: > "$GH_LOG"; stage "[$(c OWNER me "$D")]" ME_LOGIN=me
assert_eq "…and not at all when every Diagnosis is by the owner" "" "$(cat "$GH_LOG")"

# What the other readers take from it: the premise (#673), the type, since when an open pull request is judged (#940), and the
# type rest mode sorts by. The owner's Diagnosis says meeting and 5 of 6; the later one, by alice, says bug and 1 of 6.
cat > "$WORK/others.py" <<'PY'
import importlib.util, sys
sys.path.insert(0, sys.argv[1] + "/lib")
import ghread, intent, openpr
spec = importlib.util.spec_from_file_location("rest_queue", sys.argv[1] + "/rest-queue.py")
rest = importlib.util.module_from_spec(spec); spec.loader.exec_module(rest)
def comment(n, assoc, login, kind, score):
    return {"id": n, "assoc": assoc, "login": login, "type": "User", "created_at": "2026-12-0%dT00:00:00Z" % n,
            "body": "## Diagnosis\n\n### Type\n%s\n\n### Complexity\nPlan\n\n### Premise\n- **Premise**: %d — because\n" % (kind, score)}
cs = [comment(1, "OWNER", "boss", "meeting", 5), comment(2, "MEMBER", "alice", "bug", 1)]
def stops(check):
    try:
        check(cs, "o/r")
    except ghread.Stop:
        return "stops"
    return "goes-on"
node = {"number": 7, "body": "x", "labels": {"nodes": []}}
print(intent.premise(cs, "o/r")[0], stops(intent.check_meeting), stops(intent.check_premise),
      openpr.window(cs, ghread.parse_iso("2026-12-05T00:00:00Z"), "o/r")[1], rest.gate_groups([node], {7: cs}, "o/r")[7][1])
PY
others() { env PATH="$STUB:$PATH" ME_LOGIN=me PERM="alice=$1" python3 -B "$WORK/others.py" "$PLUGIN/scripts" 2>&1 | tail -n 1; }
assert_eq "the other readers go by the owner's Diagnosis when the later author can only read" "5 stops stops 1 meeting" "$(others read)"
assert_eq "… and by the later one when its author can write" "1 goes-on goes-on 2 bug" "$(others write)"

print_summary
