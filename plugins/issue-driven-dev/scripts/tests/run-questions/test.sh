#!/usr/bin/env bash
# Test: scripts/run-questions.py and scripts/lib/runquestions.py (#918): a run prints its questions, waits once, and
# what nobody answered never counts as agreed.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
RQ="$PLUGIN/scripts/run-questions.py"
W=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT
export IDD_RUN_QUESTIONS_TEST=1 IDD_RUNS_DIR="$W/runs" CLAUDE_CODE_SESSION_ID=s-1 IDD_NOW=1800000000
export TMPDIR="$W/tmp"; mkdir "$TMPDIR"   # the mark of a run that could not write its list goes there
rq() { OUT="$(python3 -I "$RQ" "$@" < "$W/in" 2> "$W/err")"; RC=$?; : > "$W/in"; }
say() { printf '%s\n' "$@" > "$W/in"; }
later() { IDD_NOW=$((IDD_NOW + $1)); export IDD_NOW; }
get() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."): d=d[int(k)] if k.isdigit() else d[k]
print(d)' "$LIST" "$1"; }
begun() { LIST="$(printf '%s\n' "$OUT" | sed -n 's/^→ questions: //p')"; RUN="$(printf '%s\n' "$OUT" | sed -n 's/^→ run: //p')"; }
new() { rm -rf "$W/runs"; rq begin --repo o/r; begun; }
count() { python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["questions"]))' "$LIST"; }
intent() { say "${1:-What does slow mean?}" "- over 1 s" "- over 5 s" "default: over 1 s"; rq ask --site ambiguity --issue 7; }
flow() { say "${1:-Go on with this plan?}" "default: implement it"; rq ask --site plan-approval --issue 7 --subject "${2:-plan-1}"; }
consent() { say "${1:-Push these commits?}" "- yes" "- no"; rq ask --site cloud-push --issue 7 --subject "${2:-abc}"; }
: > "$W/in"

echo "the list"
new
assert_eq "begin: exit 0 and the path is printed" "0 → questions: $W/runs/s-1.$RUN.json" "$RC $(printf '%s\n' "$OUT" | head -1)"
assert_eq "the folder is this account's alone" "700 600" "$(python3 -I -c 'import os,sys
print(*("%o" % (os.stat(p).st_mode & 0o777) for p in sys.argv[1:]))' "$W/runs" "$LIST")"
intent
assert_grep "ask prints the question" "❓ q1 · #7 · What does slow mean?" "$OUT"
assert_grep "...its options" "2. over 5 s" "$OUT"
assert_grep "...and what happens without an answer" "→ no answer: over 1 s" "$OUT"
intent; assert_grep "the same question asked again keeps its id" "→ id: q1  state: open" "$OUT"
rq begin --repo o/r --join yes; assert_eq "--join goes on with the run" "$RUN 1" "$(get run) $(count)"
rq begin --repo o/r; assert_eq "begin once more, without --join: refused, and the list stays" "1 open" "$RC $(get questions.0.state)"
assert_grep "...saying that the other run can still be going on" "can still be going on" "$(cat "$W/err")"; assert_grep "...and what --replace does" "It ends that run's list" "$(cat "$W/err")"
OLD="$LIST" OLDRUN="$RUN"; later 1; rq begin --repo o/r --replace yes; begun; refute "--replace: a list of its own" [ "$OLDRUN" = "$RUN" ]
say "over 5 s"; rq answer --id q1 --redo yes; assert_eq "an id of the earlier run is still answered there" "0 redo" "$RC $(LIST="$OLD" get questions.0.state)"
rq check --issue 7 --run "$OLDRUN"; assert_exit "...and holds the merge of that run, not of this one" "1 0" "$RC $(rq check --issue 7 --run "$RUN"; echo "$RC")"
rq done --id q1; rq check --issue 7 --run "$OLDRUN"; assert_exit "...until the work is changed" 0 "$RC"
rq report --run "$OLDRUN"; assert_grep "the report of the earlier run" "over 5 s" "$OUT"
flow; assert_grep "the ids go on" "→ id: q2 " "$OUT"
say "x" "default: y"; rq ask --site no-such-site --issue 7; assert_exit "a place that is not on the list" 64 "$RC"
say "x"; rq ask --site sweep --issue 7; assert_exit "a question without a default" 64 "$RC"
say "x" "default: y"; rq ask --site other-action --issue 7; assert_exit "a consent question cannot bring its own default" 64 "$RC"
say "x"; rq ask --site cloud-push --issue 7; assert_exit "consent to a push names the commit" 64 "$RC"
say "x"; rq ask --site other-action --issue 7 --subject abc; assert_exit "another place takes no subject" 64 "$RC"
say "x" "default: y"; rq ask --site plan-approval --issue 7; assert_exit "a plan names its digest" 64 "$RC"

echo "the same question once more"
new; flow "Go on with this plan?" plan-1; say "revise it"; rq answer --id q1 --redo no
flow "Go on with this plan?" plan-2; assert_grep "a revised plan is a new question" "→ id: q2  state: open" "$OUT"
flow "Go on with this plan?" plan-2; assert_grep "...and only once" "→ id: q2  state: open" "$OUT"
say "Tests failed. Go on?"; rq ask --site spec-failure --issue 7; say "try again"; rq answer --id q3 --consent yes
say "Tests failed. Go on?"; rq ask --site spec-failure --issue 7; assert_grep "a question that was answered is asked again" "→ id: q4  state: open" "$OUT"
consent "Push these?" c1; consent "Push these, and the tag?" c1; assert_grep "another text about the same commit is another question" "→ id: q6  state: open" "$OUT"

echo "one wait"
new; intent; flow
rq default --id q1; assert_exit "no default before the wait" 1 "$RC"
rq wait --id q1; assert_eq "the wait starts" "waiting" "$OUT"
later 119; rq wait --id q1; assert_eq "119 seconds" "waiting" "$OUT"
rq default --id q1; assert_exit "...and no default yet" 1 "$RC"
later 1; rq wait --id q1; assert_eq "120 seconds" "away" "$OUT"
rq default --id q1; assert_eq "the default is taken" "0 defaulted" "$RC $(get questions.0.state)"
rq wait --id q2; assert_eq "the next question does not wait" "away" "$OUT"
later 130; rq wait --id q1; assert_eq "a question settled long ago" "away" "$OUT"
say "over 5 s"; rq answer --id q1; assert_exit "a late answer says whether the work changes" 64 "$RC"
say "over 5 s"; rq answer --id q1 --redo yes; assert_eq "a late answer" "0 redo" "$RC $(get questions.0.state)"
rq wait --id q2; assert_eq "the person is there again: the next question waits" "waiting" "$OUT"
rq done --id q1; assert_eq "the work follows the answer" "answered" "$(get questions.0.state)"
say ""; rq answer --id q2; assert_exit "an answer without words" 64 "$RC"
new; intent; say "over 5 s"; rq answer --id q1; assert_exit "an open question too: its default may be in use" 64 "$RC"
say "over 5 s"; rq answer --id q1 --redo yes; rq check --issue 7 --run "$RUN"; assert_exit "...and then it holds the merge" 1 "$RC"
new; flow; flow "b" p2; rq wait --id q1; later 130; rq wait --id q1; rq default --id q1; say "x"; rq answer --id q2 --redo no
flow "Go on with this plan?" plan-1; rq wait --id q1; assert_eq "an old default is still away" "away" "$OUT"
flow "c" p3; rq wait --id q3; assert_eq "...and does not send the person away" "waiting" "$OUT"
new; flow; rq wait --id q1; later 110; rq present; later 110; rq wait --id q1
assert_eq "wait, I am reading: the time begins anew, the question stays open" "waiting open" "$OUT $(get questions.0.state)"
later 121; rq wait --id q1; assert_eq "...and ends too" "away" "$OUT"
rq present; rq wait --id q1; assert_eq "...and once more after that" "waiting" "$OUT"
new; flow; rq wait --id q1; later -50; rq wait --id q1; assert_eq "a clock that went back does not hold the run" "away" "$OUT"

echo "what holds the merge"
ok() { rq check --issue "${1:-7}" --run "$RUN"; }
new; flow; consent; ok; assert_exit "a plan nobody approved, and a consent nobody gave, do not" 0 "$RC"
intent; ok; assert_exit "a question about the issue does" 1 "$RC"
ok 8; assert_exit "...not the merge of another issue" 0 "$RC"
later 121; rq wait --id q3; later 121; rq wait --id q3; rq default --id q3; ok; assert_exit "...also after its default was taken" 1 "$RC"
say "over 5 s"; rq answer --id q3 --redo yes; ok; assert_exit "...and while the work does not follow the answer" 1 "$RC"
rq done --id q3; ok; assert_exit "answered and done: it does not" 0 "$RC"
say "which one?" "default: the first"; rq ask --site multi-finding --issue none; say "what?" "default: x"; rq ask --site layer-v --issue none
ok; assert_exit "a question from before the number holds every issue" 1 "$RC"
new; rq check --issue 7 --run 0123456789abcdef; assert_exit "the list of another run" 1 "$RC"
for bad in '' '{' '[]' '{"schema":2}'; do printf '%s' "$bad" > "$LIST"; rq check --issue 7 --run "$RUN"; assert_exit "a list that reads [$bad]" 1 "$RC"; done
new; intent; python3 -I - "$LIST" <<'P'
import json,sys
d=json.load(open(sys.argv[1])); d["questions"][0]["class"]="flow"; json.dump(d,open(sys.argv[1],"w"))
P
ok; assert_exit "a class the table does not give" 1 "$RC"
rm "$LIST"; ok; assert_exit "no list" 1 "$RC"
ln -s "$W/other" "$LIST"; ok; assert_exit "a link in place of the list" 1 "$RC"
# the lists that were begun after the run: of this session, and of one that took the run over
new; A="$LIST" AR="$RUN"; rq begin --repo o/r --replace yes; begun; B="$LIST"
held() { rq check --issue 7 --run "$AR"; echo "$RC"; }
assert_eq "a later list without a question" 0 "$(held)"
intent; assert_eq "a later list asks about the issue: held" 1 "$(held)"; assert_grep "...and the reason names it" "in a later question list of this session has no answer" "$(cat "$W/err")"
say "over 5 s"; rq answer --id q1 --redo no; assert_eq "...answered" 0 "$(held)"
flow; say "another way"; rq answer --id q2 --redo yes; assert_eq "...the work does not follow an answer yet" 1 "$(held)"; rq done --id q2
say "x" "default: y"; rq ask --site ambiguity --issue 8; assert_eq "...about another issue" 0 "$(held)"
export CLAUDE_CODE_SESSION_ID=s-2; rq begin --repo O/R; begun; intent; assert_eq "a list of another session about the issue" 1 "$(held)"
assert_grep "...a new session finds the list of the run as well" "of this session has no answer" "$(cat "$W/err")"
cp "$LIST" "$W/keep"; sed -i.bak 's/"repo": "O\/R"/"repo": "o\/other"/' "$LIST"; rm "$LIST.bak"; assert_eq "...about another repository" 0 "$(held)"
sed 's/"asked_at": "[^"]*"/"asked_at": "2026-01-01T00:00:00Z"/' "$W/keep" > "$LIST"; assert_eq "...asked before the run" 0 "$(held)"
printf '{' > "$LIST"; touch -d @$((IDD_NOW + 5)) "$LIST"; assert_eq "...written since and not readable" 1 "$(held)"
touch -d @$((IDD_NOW - 5)) "$LIST"; assert_eq "...not readable, and older than the run" 0 "$(held)"
export CLAUDE_CODE_SESSION_ID=s-1

echo "consent"
released() { rq released --subject "${1:-abc}"; }
new; consent; released; assert_exit "nobody answered" 1 "$RC"
later 121; rq wait --id q1; later 121; rq wait --id q1; rq default --id q1; released; assert_exit "silence is not consent" 1 "$RC"
assert_grep "...and the action is not done" "the action is not done" "$OUT$(rq default --id q1; echo "$OUT")"
say "yes"; rq answer --id q1; assert_exit "an answer says yes or no" 64 "$RC"
say "yes, push"; rq answer --id q1 --consent yes; released; assert_exit "agreed" 0 "$RC"
released abd; assert_exit "another commit" 1 "$RC"
say "no, wait"; rq answer --id q1 --consent no; released; assert_exit "taken back" 1 "$RC"
say "yes"; rq answer --id q1 --consent yes --redo no; assert_exit "consent has no redo" 64 "$RC"
say "yes"; rq answer --id q1 --consent yes; consent "Push these, and the tag?" abc; released; assert_exit "another question about it is open" 1 "$RC"
say "yes"; rq answer --id q2 --consent yes; released; assert_exit "...and agreed" 0 "$RC"
later 86401; released; assert_exit "the answer of a run nobody wrote to for a day stands" 0 "$RC"
released abd; assert_exit "...and about another commit there is no run" 4 "$RC"
new; consent; rq end; released; assert_exit "the run ended: its silence is no consent" 1 "$RC"
say "yes, now"; rq answer --id q1 --consent yes; released; assert_exit "...an answer after the end is" 0 "$RC"
rq begin --repo o/r; begun; released; assert_exit "a new run asks for itself" 1 "$RC"; consent; say "no"; rq answer --id q2 --consent no; rq end
released; assert_exit "the last run that asked counts" 1 "$RC"
new; rq end; released; assert_exit "the run ended and nobody asked" 4 "$RC"
new; say "x"; rq ask --site premise --issue 7; say yes; rq answer --id q1 --consent yes; released ""; assert_exit "no subject" 1 "$RC"
new; printf '{' > "$LIST"; released; assert_exit "a list that cannot be read" 3 "$RC"
new; printf 'null' > "$W/runs/s-1.json"; released; assert_exit "a pointer that cannot be read" 3 "$RC"
( unset CLAUDE_CODE_SESSION_ID; python3 -I "$RQ" released --subject abc > /dev/null 2>&1; echo $? ) > "$W/rc"; assert_eq "a session without an id" 3 "$(cat "$W/rc")"

# every place that asks for consent: silence does nothing, and only --consent answers
for site in $(python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import runquestions as r; print(*(s for s in r.SITES if r.SITES[s] == "consent"))' "$PLUGIN/scripts/lib"); do
  sub=(); case "$site" in cloud-post|cloud-push|pr-check) sub=(--subject abc) ;; esac
  new; say "May I?"; rq ask --site "$site" --issue 7 "${sub[@]}"; printed="$OUT"; rq wait --id q1; later 121; rq wait --id q1; rq default --id q1
  assert_eq "$site: silence" "yes yes 1" "$(grep -q "no answer: the action is not done" <<< "$printed" && echo yes) $(grep -q "the action is not done" <<< "$OUT" && echo yes) $(released; echo "$RC")"
  say "ok"; rq answer --id q1 --redo no; assert_eq "$site: an answer says yes or no" "64 None" "$RC $(get questions.0.consent)"
done

echo "the end and the report"
new; intent; flow "Plan (see #12) @someone \`x\`?"; consent "secret text"; rq end --join yes; assert_eq "--join: the run goes on" "None" "$(get ended_at)"
rq report; assert_grep "an open question is reported as not answered" "no answer — over 1 s" "$OUT"
say "secret words"; rq answer --id q1 --redo no; BEFORE="$(rq report --format pr; echo "$OUT")"; rq end
assert_eq "open questions take their default at the end" "defaulted" "$(get questions.1.state)"
rq report; assert_grep "the report holds the person's words" "“secret words”" "$OUT"
rq report --format pr; refute "the pull request does not" grep -q "secret words" <<< "$OUT"
assert_grep "...a mention and an issue number are not live there" "\`Plan (see no. 12) (at)someone 'x'?\`" "$OUT"
refute "...and a question about its own commit is not in it" grep -q "cloud-push\|secret text" <<< "$OUT"
assert_eq "...nor does the end change it" "$BEFORE" "$OUT"
new; say "Post: private words?"; rq ask --site pasted-text --issue 7; rq report --format pr
refute "the text that asks for consent is not published" grep -q "private words" <<< "$OUT"; assert_grep "...the question is listed" "pasted-text" "$OUT"
rq end
rq report --issue 9; assert_eq "another issue" "Questions: none" "$OUT"
say "x" "default: y"; rq ask --site sweep --issue 7; assert_exit "no question after the end" 1 "$RC"
mkdir -p "$W/ro"; : > "$W/ro/file"; IDD_RUNS_DIR="$W/ro/file" python3 -I "$RQ" begin --repo o/r > /dev/null 2>&1; assert_exit "a list that cannot be written" 3 $?
later 0; rm -rf "$W/runs"; released; assert_exit "...then a run goes on without one, in every folder" 3 "$RC"
rq end; released; assert_exit "...until it ends" 4 "$RC"
new; for _ in 1 2 3 4 5 6; do printf 'q %s\ndefault: d\n' "$_" | python3 -I "$RQ" ask --site sweep --issue 7 > /dev/null 2>&1 & done; wait
assert_eq "six at once: none is lost" 6 "$(count)"
new; rq active; assert_exit "a run goes on" 0 "$RC"; rq end; rq active; assert_exit "no run after the end" 4 "$RC"
new; flow; rq active --directive yes; assert_exit "called by the run" 0 "$RC"
rq active --directive no; assert_eq "called without the directive: refused, and nothing is ended" "1 open None" "$RC $(get questions.0.state) $(get ended_at)"
assert_grep "...because it cannot be told whether the run goes on" "cannot be told from here" "$(cat "$W/err")"
rq end; rq active --directive no; assert_exit "...and after the end no run is going on" 4 "$RC"
# the text and the table agree: a place that asks names a site of the table, whose class decides what silence does
docs_sites() { grep -rhoE -- "--site '?[a-z][a-z-]+" "$PLUGIN/skills" "$PLUGIN/references" "$PLUGIN/rules" | sed "s/.*[ ']//" | sort -u; }
table_sites() { python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import runquestions; print("\n".join(sorted(runquestions.SITES)))' "$PLUGIN/scripts/lib" | LC_ALL=C sort -u; }
assert_eq "every --site in the text is in the table" "" "$(LC_ALL=C comm -23 <(docs_sites | LC_ALL=C sort -u) <(table_sites) | tr '\n' ' ')"
assert_eq "every site of the table is asked somewhere in the text" "" "$(LC_ALL=C comm -13 <(docs_sites | LC_ALL=C sort -u) <(table_sites) | tr '\n' ' ')"
print_summary
