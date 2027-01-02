#!/usr/bin/env bash
# rest-dependencies suite (#1000) — rest-queue.py leaves an issue alone while an issue it depends on is open.
# The scenarios, the fake GitHub and the helpers are those of ../rest-queue (lib.sh, scenario.py, fake-gh.py).

set -u
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../rest-queue/lib.sh"

lst() { rq list --repo "$REPO" --json 2> "$S/err"; }
of() { # issue → its class, and what the list says it waits for
  python3 -c '
import json, sys
d, n = json.loads(sys.argv[1]), int(sys.argv[2])
print(next(k for k, v in d["classes"].items() if n in v) + "|" + d["why"].get(str(n), ""))' "$(lst)" "$1"
}
native() { printf '%s' "$2" > "$G/deps-$1.json"; }   # issue JSON → GitHub's own list of it

# spec-example: idd-all-rest / the two records of a dependency say the same
echo "── one record or both ──"
new both 5 6:by=5 7 8:by=5; native 7 '[{"number":5,"state":"open"}]'; native 8 '[{"number":5,"state":"open"}]'
for n in 6 7 8; do assert_eq "#$n waits for #5 (the line, GitHub's list, both)" "blocked|waits for #5" "$(of $n)"; done
assert_eq "only the one they wait for is to run" "[5]" "$(lst | jget order)"
rq list --repo "$REPO" > "$S/list.out"
assert_output_grep "the plain list says it too" "  #6 waits for #5" "$S/list.out"

# spec-example: idd-all-rest / an issue whose prerequisite is closed is run in the same run
echo "── the prerequisite is closed while the run goes on ──"
new turn 5:html=body-verified 6:by=5 9; run start --path PR --review no > "$S/start.out" 2>&1
assert_eq "#5 stands at verified: #6 is not handed out, #9 is" 9 "$(run next 2> /dev/null | jget next)"
run record --issue 9 --reason x > /dev/null 2>&1
issues 6:by=5 9; echo completed > "$G/closed-5"
assert_eq "#5 was closed: the same run hands out #6" 6 "$(run next 2> /dev/null | jget next)"
new report 5:html=body-verified 6:by=5; run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1
run report > "$S/report.out" 2>&1; assert_output_grep "the report says what #6 waits for" "  #6 waits for #5" "$S/report.out"

echo "── closed as not planned ──"
new unplanned 6:by=5; echo not_planned > "$G/closed-5"
assert_eq "it is released" "candidate|" "$(of 6)"
run start --path PR --review no > "$S/start.out" 2>&1
assert_output_grep "… and the list says so" "  #6 depended on #5 was closed as not planned: it waits for it no longer" "$S/start.out"
run next > /dev/null 2>&1; run record --issue 6 --reason x > /dev/null 2>&1; run report > "$S/report.out" 2>&1
assert_output_grep "… and the report" "it depended on #5 was closed as not planned" "$S/report.out"

echo "── closed as a duplicate ──"
new dup 5 6:by=8 7:by=5; echo duplicate > "$G/closed-8"; native 7 '[{"number":9,"state":"closed","state_reason":"duplicate"}]'
DUP="which was closed as a duplicate: point the dependency at the issue it duplicates"
assert_eq "the work may be open under another number: it is held" "blocked|depends on #8, $DUP" "$(of 6)"
assert_eq "… also beside one that is open" "blocked|waits for #5; depends on #9, $DUP" "$(of 7)"

# spec-example: idd-all-rest / issues that wait for each other
echo "── issues that wait for each other ──"
new ring 1:by=2 2:by=1 3:by=4 4:by=5 5:by=3 6:by=1 7:by=7
assert_eq "two" "blocked|waits for #2; these wait for each other: #1, #2" "$(of 1)"
assert_eq "three" "blocked|waits for #5; these wait for each other: #3, #4, #5" "$(of 4)"
assert_eq "one that waits for a ring is not in it" "blocked|waits for #1" "$(of 6)"
assert_eq "itself" "blocked|waits for #7; these wait for each other: #7" "$(of 7)"
new ring-held 1:by=2 2:by=3,labels=parking-lot 3:by=1,blocking=upstream 4:by=5 5:labels=parking-lot; native 5 '[{"number":6,"state":"open"}]'
assert_eq "one whose other members are held back by something else" "blocked|waits for #2; these wait for each other: #1, #2, #3" "$(of 1)"
assert_eq "… and no ring where there is none" "blocked|waits for #5" "$(of 4)"

# spec-example: idd-all-rest / a dependency that cannot be read
echo "── another repository, and what cannot be read ──"
U="dependencies-unread|its dependencies could not be read: "
new other 1 2 3 4 5 6 7:by=40 8:by=41 9:by=42 10
native 1 '[{"number":3,"state":"open","repo":"o/other"}]'; native 2 '[{"number":3,"state":"closed","state_reason":"completed","repo":"o/other"}]'
echo 'gh: Resource not accessible by integration (HTTP 403)' > "$G/deps-3.fail"; echo 2 > "$G/deps-total-3"
echo 'gh: Not Found (HTTP 404)' > "$G/deps-4.fail"; echo 1 > "$G/deps-total-4"
native 5 '[{"number":3,"state":"closed","repo":"o/other"}]'; echo 2 > "$G/deps-total-5"
echo none > "$G/deps-total-6"
: > "$G/issue-41.fail"; echo "o/other 12" > "$G/elsewhere-42"
assert_eq "open in another repository" "blocked|waits for o/other#3" "$(of 1)"
assert_eq "closed there" "candidate|" "$(of 2)"
assert_eq "403" "${U}gh: Resource not accessible by integration (HTTP 403)" "$(of 3)"
assert_eq "404" "${U}gh: Not Found (HTTP 404)" "$(of 4)"
assert_eq "fewer than GitHub counts" "${U}GitHub counts 2 and shows 1: the others cannot be seen from here" "$(of 5)"
assert_eq "no count" "${U}GitHub's answer has no count of them" "$(of 6)"
assert_eq "a number that does not exist" "${U}#40: gh: Not Found (HTTP 404)" "$(of 7)"
assert_eq "a read that fails" "${U}#41: gh: Server Error (HTTP 500)" "$(of 8)"
assert_eq "one that was moved to another repository" "blocked|waits for o/other#12" "$(of 9)"
assert_eq "the other issues are classified as usual" "[2,10]" "$(lst | jget order)"
rq list --repo "$REPO" > "$S/list.out"
assert_output_grep "the class has words of its own" "what the issue depends on could not be read (6): #3 #4 #5 #6 #7 #8" "$S/list.out"
: > "$G/deps-summary.fail"; rq list --repo "$REPO" > "$S/out" 2> "$S/err"
assert_eq "the counts of the open issues cannot be read at all: no list" "3|" "$?|$(cat "$S/out")"

echo "── the line in the body ──"
new line 5 1:quote="blocked by #5" 2:quote="Blocked by #5 and #6" 3:quote="Blocked by o/r#5" 4:quote="Something else #5" 6:by=5 7
L="${U}this line cannot be read: "; FORM=' — write `> Blocked by #N` or `> Blocked by #N — reason`, one issue a line'
assert_eq "another letter case" "${L}blocked by #5$FORM" "$(of 1)"
assert_eq "two in one line" "${L}Blocked by #5 and #6$FORM" "$(of 2)"
assert_eq "a repository before the number" "${L}Blocked by o/r#5$FORM" "$(of 3)"
assert_eq "another quote is no dependency" "candidate|" "$(of 4)"
new reason 5 1:quote="Blocked by #5 — needs its schema" 2:quote="Blocked by #5 (the schema)" 3:quote="Blocked by #5（先有 schema）" \
  4:quote="Blocked by #5 — and #6" 6 7:quote="Blocked by #5 (see o/r#6)" 8:quote="Blocked by #5 until monday"
for n in 1 2 3; do assert_eq "a reason after the number ($n)" "blocked|waits for #5" "$(of $n)"; done
for n in 4 7 8; do assert_grep "a second issue, or words without a mark before them ($n): not guessed at" "${L}Blocked by #5" "$(of $n)"; done
TEXTS='import sys; sys.path.insert(0, sys.argv[1]); import dependencies, rendered; print(dependencies.body_targets(rendered.parse(sys.argv[2])))'
reads() { python3 -B -c "$TEXTS" "$PLUGIN/scripts/lib" "$1"; }
assert_eq "two lines of one quote" "([50, 51], [])" "$(reads '<blockquote>
<p dir="auto">Blocked by <a href="u">#50</a><br>
Blocked by <a href="u">#51</a></p>
</blockquote>')"
assert_eq "a code block, a paragraph, a list, a quote in a quote: none" "([], [])" \
  "$(reads '<pre><code>&gt; Blocked by #50</code></pre><p>Blocked by #50</p><blockquote><pre>Blocked by #1</pre><ul><li>Blocked by #2</li></ul><blockquote><p>Blocked by #3</p></blockquote></blockquote>')"

echo "── no dependency: nothing changes ──"
new none 5 9:diag=Simple 7:blocking=upstream; rq list --repo "$REPO" > "$S/list.out"
assert_eq "the list is what it was" "open issues: 3
to run (2): #9 #5
  diagnosed 1, not diagnosed 1
waiting for a person (0): -
blocked (1): #7
already verified (0): -" "$(sed -n 1,6p "$S/list.out")"
refute_output_grep "… without a word about dependencies" "depend" "$S/list.out"
assert_eq "one read for the counts, and none for an issue" "1 0" "$(grep -c 'issues?state=open' "$G/calls.log") $(grep -c 'blocked_by' "$G/calls.log")"

# spec-example: idd-all-rest / a dependency that came after the issue was handed out
echo "── looked at again before the implementation ──"
new again 5:diag=premise1; begin
run recheck --issue 5 > /dev/null 2>&1; assert_exit "nothing it waits for: goes on" 0 "$?"
native 5 '[{"number":8,"state":"open"}]'; run recheck --issue 5 > /dev/null 2> "$S/err"
assert_exit "a dependency since the hand-out: not implemented" 1 "$?"; assert_output_grep "… saying on what" "#5 waits for #8 — it is not implemented" "$S/err"
echo 'gh: Not Found (HTTP 404)' > "$G/deps-5.fail"; run recheck --issue 5 > /dev/null 2> "$S/err"
assert_exit "GitHub refuses to say them: not implemented" 1 "$?"; assert_output_grep "… saying so" "could not be read" "$S/err"
echo 'gh: Bad Gateway (HTTP 502)' > "$G/deps-5.fail"; run recheck --issue 5 > /dev/null 2> "$S/err"
assert_exit "a read that failed is no verdict on the issue" 3 "$?"; assert_output_grep "… saying so" "HTTP 502" "$S/err"

# spec-example: idd-all-rest / an open pull request whose issue waits for another one
echo "── an open pull request ──"
for how in diag=premise1 html=body-verified,diag=premise1; do
  new "pr-${how%%=*}" "5:$how" 9; pr_branch idd/5-x > /dev/null; open_pr 77 idd/5-x 5; native 5 '[{"number":8,"state":"open"}]'
  run start --path PR --review no > "$S/start.out" 2>&1
  assert_eq "($how) the pull request is not taken over" 9 "$(run next 2> /dev/null | jget next)"
  assert_eq "($how) … and the run says what its issue waits for" "#5, which it declares: waits for #8" "$(left_reason 77)"
done
new pr-later 5:diag=premise1 7:diag=premise1; pr_branch idd/5-x > /dev/null; pr_branch idd/7-x > /dev/null
open_pr 70 idd/5-x 5; open_pr 71 idd/7-x 7; native 5 '[{"number":7,"state":"open"}]'
run start --path PR --review no > /dev/null 2>&1
assert_eq "the pull request of #7 first, since #5 waits for it" 71 "$(run next 2> /dev/null | jget pr)"
run record --issue 7 --reason merged > /dev/null 2>&1
issues 5:diag=premise1; native 5 '[{"number":7,"state":"closed","state_reason":"completed"}]'
python3 -c 'import json,sys; p=sys.argv[1]; d=[x for x in json.load(open(p)) if x["number"]!=71]; json.dump(d,open(p,"w"))' "$G/prs-open.json"
assert_eq "#7 was closed: the same run takes the pull request of #5 over" 70 "$(run next 2> "$S/err" | jget pr)"

new pr-alone 5:diag=premise1 7:diag=premise1 9; pr_branch idd/5-x > /dev/null; open_pr 70 idd/5-x 5; native 5 '[{"number":7,"state":"open"}]'
run start --path PR --review no > /dev/null 2>&1
assert_eq "#5 waits for #7, which has no pull request: #7 is handed out as an issue" "7 <missing>" "$(run next 2> /dev/null > "$S/next"; echo "$(jget next < "$S/next") $(jget pr < "$S/next")")"
run record --issue 7 --reason merged > /dev/null 2>&1
pr_branch idd/7-x > /dev/null; open_pr 71 idd/7-x 7   # the pull request this very run opened for #7
assert_eq "#7 is still open: the run goes on with #9" 9 "$(run next 2> /dev/null | jget next)"
assert_eq "… and does not judge a pull request opened since" "<not left>" "$(left_reason 71)"
run record --issue 9 --reason x > /dev/null 2>&1
issues 5:diag=premise1; native 5 '[{"number":7,"state":"closed","state_reason":"completed"}]'
assert_eq "#7 was closed: the pull request of #5 is taken over, not existing work" "5 70" "$(run next 2> "$S/err" > "$S/next"; echo "$(jget next < "$S/next") $(jget pr < "$S/next")")"
run record --issue 5 --reason x > /dev/null 2>&1; run report > "$S/report.out" 2>&1
refute_output_grep "… and the report does not say that it waits" "waits for #7" "$S/report.out"

print_summary rest-dependencies
