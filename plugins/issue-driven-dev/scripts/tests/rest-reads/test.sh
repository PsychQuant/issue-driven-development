#!/usr/bin/env bash
# rest-reads suite (#995) — what rest mode reads where GitHub GraphQL is blocked: the open issues over REST, with a cache;
# who edited a body last; and a repository without a CI configuration. Rest mode is still refused in a cloud session, so
# cloud.py calls the functions. The scenarios are those of ../rest-queue.

set -u
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../rest-queue/lib.sh"

export IDD_REST_CACHE="$WORK/rest-cache"
cloud() { python3 "$HERE/cloud.py" "$@"; }
scene() { new "$@"; rm -rf "$IDD_REST_CACHE"; }   # a scenario, with nothing read before
clist() { cloud list --repo "$REPO" --json; }
calls() { grep -c "${1:-.}" "$G/calls.log" || true; }   # [pattern] → how many calls of gh
of() { # JSON issue → its class and the reason
  python3 -c '
import json, sys
d, n = json.loads(sys.argv[1]), sys.argv[2]
print(next(k for k, v in d["classes"].items() if int(n) in v) + "|" + d["why"].get(n, ""))' "$1" "$2"
}

echo "── still refused ──"
scene refused 5
OUT=$(CLAUDE_CODE_REMOTE=true rq list --repo "$REPO" 2>&1); assert_eq "list in a cloud session is refused, as before" 3 "$?"
assert_grep "… with the reason" "does not run in a Claude Code cloud session" "$OUT"
OUT=$(CLAUDE_CODE_REMOTE=true rq args --); assert_eq "… and so is the invocation" refuse "$(printf '%s' "$OUT" | jget mode)"

# spec-example: idd-all-rest / the same issues through both reads
echo "── the same issues through both reads ──"
same() { # label issue-spec… → one scenario, read locally (GraphQL) and as in a cloud session (REST): the same answer
  local label="$1" a b; shift
  scene "same-$((++K))" "$@"; printf '{"permission": "read", "role_name": "read"}' > "$G/perm-outsider.json"; : > "$G/perm-helper-bot.500"; : > "$G/perm-botty.404"; : > "$G/perm-an-app.404"
  printf '[{"number":5,"state":"open"},{"number":3,"state":"open","repo":"o/other"}]' > "$G/deps-31.json"; echo none > "$G/deps-total-32"
  a=$(rq list --repo "$REPO" --json); : > "$G/no-graphql"; b=$(clist)
  assert_eq "$label: the same answer" "$a" "$b"
  assert_eq "$label: and not an empty one" "$#" "$(printf '%s' "$b" | jget open)"
}
K=0
same "every class" 1:author=outsider,new=yes 2:author=botty,new=yes 3:author=none,new=yes 5:labels=epic,new=yes 6:html=body-two-rows,new=yes \
  7:labels=parking-lot,new=yes 8:diag=parked,new=yes 9:blocking=upstream,new=yes 10:diag=meeting,new=yes 11:html=body-verified,new=yes \
  12:html=body-fenced-phase,diag=Plan,new=yes 13:new=yes 14:diag=Simple,new=yes 16:commenter=outsider,new=yes 17:bot=helper-bot,new=yes \
  18:commenter=outsider,comments=130,new=yes 21:author=bot:an-app,new=yes 19:html=body-tracking,new=yes 20:diag=Simple,comments=130,new=yes
same "edited since: the classes that come before the question are the same" 5:labels=epic 7:labels=parking-lot 9:blocking=upstream \
  10:diag=meeting 11:html=body-verified 16:commenter=outsider 1:author=outsider 6:html=body-two-rows
same "who released an issue" 1:unlabeled=parking-lot/outsider,new=yes 2:unlabeled=Epic/outsider,new=yes 4:reopened=outsider,new=yes \
  5:unlabeled=parking-lot/me,new=yes 7:unlabeled=bug/outsider,new=yes 8:unlabeled=parking-lot/outsider+parking-lot/me,new=yes \
  9:unlabeled=parking-lot/me+parking-lot/outsider,new=yes 10:reopened=none,new=yes 11:unlabeled=parking-lot/bot:helper-bot,new=yes \
  15:unlabeled=epic/me+bug/outsider,reopened=outsider+me,new=yes 16:unlabeled=bug/none,new=yes 17:reopened=none+me,new=yes
same "dependencies" 5:new=yes 6:by=5,new=yes 30:by=40,new=yes 31:new=yes 32:new=yes
same "a Diagnosis with the digest of the body" 5:diag=premise1,stamped=yes 6:diag=Plan,stamped=yes

# spec-example: idd-all-rest / who edited the body last, over REST
echo "── who edited the body last ──"
scene editor 1:new=yes 2 3:diag=Simple 4:diag=Simple,stamped=yes 5:diag=Simple,stamped=status 6:diag=Simple,stamped=other 7:author=outsider \
  8:by=2 9:html=body-verified
printf '{"permission": "read", "role_name": "read"}' > "$G/perm-outsider.json"
: > "$G/no-graphql"; OUT=$(clist); U="editor-unknown|"
assert_eq "nothing ever happened to it" "candidate|" "$(of "$OUT" 1)"
assert_eq "no Diagnosis" "${U}no Diagnosis that counts vouches for the text" "$(of "$OUT" 2)"
assert_eq "a Diagnosis without the digest" "${U}its newest Diagnosis has no digest of the text (it is from before #350, or was broken off)" "$(of "$OUT" 3)"
assert_eq "a Diagnosis of this very text" "candidate|" "$(of "$OUT" 4)"
assert_eq "Current Status was changed by something else" "${U}its Current Status is not as idd-update wrote it" "$(of "$OUT" 5)"
assert_eq "the text was changed since" "${U}the text is not the one its newest Diagnosis read" "$(of "$OUT" 6)"
assert_eq "an author who cannot write is an outsider, whoever edited" "outsider|" "$(of "$OUT" 7)"
assert_eq "one that waits is blocked" "blocked|waits for #2" "$(of "$OUT" 8)"
assert_eq "only what can be told is run" "[4,1]" "$(printf '%s' "$OUT" | jget order)"
OUT=$(cloud list --repo "$REPO")
assert_grep "the plain list has words of its own for it" "it cannot be told who edited the body last, so nobody vouches for the text (4): #2 #3 #5 #6" "$OUT"
assert_grep "… and one line for the issues with the same reason" "  #5: its Current Status is not as idd-update wrote it" "$OUT"
mkdir -p "$S/noparser/markdown_it"; echo 'raise ImportError("no parser")' > "$S/noparser/markdown_it/__init__.py"
OUT=$(PYTHONPATH="$S/noparser:$PYTHONPATH" clist)
assert_grep "no Markdown parser: not run, and it says why" "${U}its text could not be compared (ImportError: no parser)" "$(of "$OUT" 4)"

# spec-example: idd-all-rest / what a second list asks GitHub
echo "── the cache ──"
scene cache 1:new=yes 2:diag=Simple,new=yes 3:commenter=me,new=yes; : > "$G/no-graphql"
A=$(clist)
assert_eq "the first list: the list, the comments of two, the events of three" "1 2 3" "$(calls 'issues?state=open') $(calls '/comments') $(calls '/events')"
: > "$G/calls.log"; assert_eq "the second says the same" "$A" "$(clist)"
assert_eq "… and asks for the list alone" "1 0 0" "$(calls 'issues?state=open') $(calls '/comments') $(calls '/events')"
assert_eq "the file is for this account only" 600 "$(stat -c %a "$IDD_REST_CACHE"/o--r.json 2> /dev/null || stat -f %Lp "$IDD_REST_CACHE"/o--r.json)"
change() { # issue python → that node changed in issues.json
  python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); x=[x for x in d if x["number"]==int(sys.argv[2])][0]; exec(sys.argv[3]); json.dump(d,open(p,"w"))' "$G/issues.json" "$@"
  : > "$G/calls.log"; }
change 1 'x["updated"]="2026-10-03T00:00:00Z"'; clist > /dev/null
assert_eq "updated_at differs: that one is asked about again" "issues/1/events" "$(grep -o 'issues/[0-9]*/[a-z]*' "$G/calls.log")"
said 3 outsider "hello" 2026-11-01T00:00:00Z; printf '{"permission": "read", "role_name": "read"}' > "$G/perm-outsider.json"
assert_eq "one more comment: it is read, though updated_at is the same" "outsider|" "$(of "$(clist)" 3)"
change 2 'x["labels"]={"totalCount":1,"nodes":[{"name":"parking-lot"}]}'; clist > /dev/null
assert_eq "other labels: likewise" 1 "$(calls 'issues/2/events')"
change 2 'x["labels"]={"totalCount":0,"nodes":[]}; x["timelineItems"]={"filteredCount":1,"nodes":[{"__typename":"UnlabeledEvent","actor":{"login":"outsider","__typename":"User"},"label":{"name":"parking-lot"},"createdAt":"2026-11-02T00:00:00Z"}]}'
assert_eq "… so a label an outsider took off is seen" "outsider|" "$(of "$(clist)" 2)"
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ); change 1 "x['updated']='$NOW'"; clist > /dev/null; : > "$G/calls.log"; clist > /dev/null
assert_eq "one that changed this very moment is not kept" 1 "$(calls 'issues/1/events')"
CLOCK='import sys; sys.path.insert(0, sys.argv[1]); import ghread, openissues as o
clock, kept = [1000000], []
at = ghread.iso(clock[0])
o.now = lambda: clock[0]
o._load = lambda repo: {}
def listed(repo):   # the reads take a minute, and the issue was changed in the second the list was read
    clock[0] += 60
    return [{"number": 1, "updated_at": at, "created_at": at, "comments": 0, "labels": [], "user": None, "body": "", "body_html": "", "deps": {}}]
o._listed, o._read_one, o._save = listed, lambda repo, i: {"key": [], "comments": [], "events": []}, lambda repo, got: kept.append(got)
o.read("o/r"); print(kept)'
assert_eq "… however long the reads took" "[{}]" "$(python3 -B -c "$CLOCK" "$PLUGIN/scripts/lib")"
echo '{"version": 1, "repo": "o/r", "issues": [' > "$IDD_REST_CACHE/o--r.json"; clist > /dev/null; assert_exit "a file that cannot be read is no file" 0 "$?"

echo "── a read that fails ──"
scene fails 1:new=yes 2:diag=Simple,new=yes 3:new=yes; : > "$G/no-graphql"; : > "$G/comments-2.fail"
OUT=$(clist 2> "$S/err"); assert_eq "the comments of one issue: no list" "3|" "$?|$OUT"
assert_output_grep "… and the reason" "could not read the comments of #2" "$S/err"
rm "$G/comments-2.fail"; : > "$G/calls.log"; clist > /dev/null
assert_eq "the next list goes on from there" "issues/2/comments issues/2/events" "$(grep -o 'issues/2/[a-z]*' "$G/calls.log" | sort | paste -sd' ' -)"
change 2 'x["comments"]["totalCount"]=5'; OUT=$(clist 2> "$S/err"); assert_eq "fewer comments than GitHub counts: no list" "3|" "$?|$OUT"
: > "$G/rest-listing.fail"; OUT=$(clist 2> /dev/null); assert_eq "the list itself: no list" "3|" "$?|$OUT"

# spec-example: idd-all-rest / what a second list asks GitHub
echo "── 150 issues ──"
scene many $(seq -f '%g:new=yes,diag=Simple' 1 150); : > "$G/no-graphql"
assert_eq "all are read" 150 "$(clist | jget open)"
N1=$(calls); : > "$G/calls.log"; clist > /dev/null; N2=$(calls)
assert_eq "the first list: 1 call for the list (2 pages), 150 for the comments, 150 for the events, 1 for the account; the second: 2" "302 2" "$N1 $N2"

# spec-example: idd-all-rest / a cloud run without a CI configuration
echo "── no CI configuration ──"
scene ci 5:new=yes; write_state 1 '[]'; rm "$T/.claude/.idd/local.json"; : > "$G/no-graphql"
OUT=$(run next 2> "$S/err"); assert_exit "locally nothing is handed out, as before" 3 "$?"
OUT=$(cloud next --cwd "$T" --repo "$REPO" --token "$TEST_TOKEN" 2> "$S/err"); assert_exit "in a cloud session the remote CI decides: handed out" 0 "$?"
assert_eq "… #5, in a clone without a configuration" "5 none" "$(printf '%s' "$OUT" | jget next) $([ -e "$(dir_of 5)/.claude/.idd/local.json" ] && echo there || echo none)"
OUT=$(cloud record --cwd "$T" --repo "$REPO" --issue 5 --token "$TEST_TOKEN" --reason x 2>&1)
assert_eq "… and recorded, with its state read over REST" stopped "$(printf '%s' "$OUT" | jget outcome)"
scene ci-bad 5:new=yes; write_state 1 '[]'; ci_config "$T" '{"ci":{"mode":"nonsense"}}'; : > "$G/no-graphql"
cloud next --cwd "$T" --repo "$REPO" --token "$TEST_TOKEN" > /dev/null 2>&1; assert_exit "a configuration that cannot be used still stops" 3 "$?"
assert_eq "the default branch comes over REST" trunk "$(echo trunk > "$G/default-branch"; CLAUDE_CODE_REMOTE=true python3 -B -c 'import importlib.util as u,sys; s=u.spec_from_file_location("q",sys.argv[1]); m=u.module_from_spec(s); s.loader.exec_module(m); print(m.default_branch("o/r"))' "$RQ")"

print_summary rest-reads
