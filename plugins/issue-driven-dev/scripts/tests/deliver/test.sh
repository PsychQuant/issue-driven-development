#!/usr/bin/env bash
# Test: every stop of a /idd-all run on the PR path ends in a pull request with a receipt, or says why not (#903,
# scripts/deliver.py, scripts/lib/receipt.py). Real git with a local origin; GitHub is fake-gh.py.
# spectra-scenario: idd-run-receipt / A run that stops leaves a pull request
# spectra-scenario: idd-run-receipt / What may not be public is withheld
# spectra-scenario: idd-run-receipt / The receipt follows the close stage
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED IDD_ALL_UNATTENDED GH_TOKEN IDD_GH_BIN IDD_GH
export GIT_AUTHOR_NAME=me GIT_AUTHOR_EMAIL=1+me@users.noreply.github.com GIT_COMMITTER_NAME=me GIT_COMMITTER_EMAIL=1+me@users.noreply.github.com
export IDD_RUNS_DIR="$W/runs" CLAUDE_CODE_SESSION_ID=s-1 IDD_CLOSE_STAGE_TEST=1 IDD_TEST_ORIGIN_ROOT="$W" IDD_CLOUD_HOLD="$W/hold" FX="$W/fx"
mkdir -p "$W/bin"; cp "$HERE/fake-gh.py" "$W/bin/gh"; chmod +x "$W/bin/gh"; export PATH="$W/bin:$PATH"
D="$PLUGIN/scripts/deliver.py"; B=idd/5-a-title

fresh() { # [commit]: a new origin and clone on the branch of issue 5, with one commit of work when asked
  cd "$W" && rm -rf "$W/o" "$W/c" "$FX" "$W/hold" "$W/runs"; mkdir -p "$FX"; echo "A title" > "$FX/title"
  git_fixture_init "$W/o/r.git" --bare -b main; git_fixture_init "$W/c" -b main; cd "$W/c" || exit 1
  git remote add origin "$W/o/r.git"; echo a > a.txt; git add a.txt; git commit -q -m base; git push -q origin main 2> /dev/null
  git checkout -q -b "$B"; [ "${1:-}" != commit ] || work b.txt
}
work() { echo work > "$1"; git add "$1"; git commit -q -m "feat: work (#5)"; }
go() { OUT="$(python3 "$D" "$@" --cwd "$W/c" --repo o/r --issue 5 2> "$W/err")"; RC=$?; LAST="$(printf '%s\n' "$OUT" | grep -i delivery | tail -1)"; }
ends() { go stop --path PR --branch "$B" --reason "$1" --security "${2-unverified}"; }
prs() { jq -r "$1" "$FX/prs.json" 2> /dev/null || echo none; }
body() { prs ".[${1:-0}].body"; }
got() { body | python3 "$D" read | jq -r "$1"; }
there() { git -C "$W/o/r.git" rev-parse -q --verify "refs/heads/$B" > /dev/null && echo pushed || echo "not pushed"; }
nothing() { assert_eq "$1: no pull request, nothing pushed" "none / not pushed" "$([ -f "$FX/prs.json" ] && echo some || echo none) / $(there)"; }

echo "a stop before any commit"
fresh; ends blocked
assert_eq "a draft pull request" "0 1 true open" "$RC $(prs length) $(prs '.[0].draft') $(prs '.[0].state')"
assert_eq "… from the branch, with the title of the issue" "$B A title (#5)" "$(prs '.[0].head.ref') $(prs '.[0].title')"
assert_eq "… that changes no file" "" "$(git -C "$W/o/r.git" diff --name-only "main...$B")"
assert_eq "the receipt says where, why and what is missing" "o/r 5 diagnose blocked waiting person false not_run 6" \
  "$(got '[.issue.repo, .issue.number, .stage, .reason, .outcome, .needs, .changes, .verify.state, (.not_done | length)] | join(" ")')"
assert_eq "… and the commit on origin" "$(git -C "$W/o/r.git" rev-parse "$B")" "$(got .commit)"
assert_grep "the last line names the pull request" "https://github.com/o/r/pull/1" "$LAST"
assert_eq "the folder of the run stays clean" "" "$(git status --porcelain)"
body > "$W/b"; prs '.[0].title' > "$W/t"
assert_eq "its text closes no issue and asks nobody" open "$(python3 "$PLUGIN/scripts/close-stage.py" pr-check --cwd "$W/c" --default main --title-file "$W/t" --body-file "$W/b" | jq -r .status)"
ends blocked; assert_eq "the same stop again: the same pull request, no second commit" "0 1 1" "$RC $(prs length) $(git rev-list --count "origin/main..$B")"

echo "a later run works on that branch and stops elsewhere"
work b.txt; ends ci-failed no
assert_eq "the same pull request, with the new state" "1 ci-failed ci true" "$(prs length) $(got '[.reason, .stage, .changes] | join(" ")')"
assert_eq "one receipt in the text" 1 "$(body | grep -c '^## Run receipt$')"

echo "a stop with commits"
fresh commit; echo half > half.txt; ends implement-stopped
assert_eq "the commits are in the pull request, and no empty one" "b.txt 1" "$(git -C "$W/o/r.git" diff --name-only "main...$B") $(git rev-list --count "origin/main..$B")"
assert_eq "what is not committed is said" true "$(got .uncommitted)"
fresh commit; ends verify-stopped; assert_eq "no verify judged them" "verify not_run retry" "$(got '[.stage, .verify.state, .needs] | join(" ")')"
fresh commit; go stop --path PR --reason ci-timeout --security no; assert_eq "a lost branch name is found" "0 $B" "$RC $(prs '.[0].head.ref')"

echo "questions"
fresh commit; python3 -I "$PLUGIN/scripts/run-questions.py" begin --repo o/r --replace yes > /dev/null
printf 'Which way?\ndefault: the short one\n' | python3 -I "$PLUGIN/scripts/run-questions.py" ask --site clarity-row --issue 5 > /dev/null; ends open-question
assert_grep "the questions of the run are in it" "Which way?" "$(body)"

echo "what is not delivered"
fresh commit; ends verify-unfinished yes; assert_eq "a security finding" "3 Delivery withheld: security" "$RC ${LAST%% —*}"; nothing "… withheld"
ends ci-failed no; assert_eq "… and a later stop does not publish those commits" "3 Delivery withheld: security" "$RC ${LAST%% —*}"; nothing "… later"
fresh commit; ends ci-failed ""; assert_eq "--security without an answer" "3 Delivery withheld: security" "$RC ${LAST%% —*}"; nothing "… not known"
fresh commit; printf 'token gh%s_abcdefghijkl\n' p > s.txt; git add s.txt; git commit -q -m "feat: s (#5)"; ends implement-stopped
assert_eq "a credential in a commit nobody verified" "3 Delivery withheld: security" "$RC ${LAST%% —*}"; nothing "… kept here"
fresh commit; echo "see /home/someone/x" > p.txt; git add p.txt; git commit -q -m "feat: p (#5)"; ends implement-stopped
assert_eq "private text in a commit" "3 Delivery withheld: privacy" "$RC ${LAST%% —*}"; nothing "… kept here"
fresh commit; touch "$FX/no-push"; ends ci-failed no; assert_eq "no write access" "3 Delivery withheld: no-write-access" "$RC ${LAST%% —*}"; nothing "… kept here"
fresh commit; ends replaced no; assert_eq "another run took over" "3 Delivery withheld: replaced" "$RC ${LAST%% —*}"; nothing "… kept here"
for r in not-started parking-lot meeting; do fresh commit; ends "$r"; assert_eq "$r" "3 → Delivery: none" "$RC ${LAST%% —*}"; nothing "$r"; done
fresh commit; go stop --path direct-commit --reason ci-failed --security no; assert_eq "a run without pull requests" "3 → Delivery: none" "$RC ${LAST%% —*}"; nothing "direct-commit"
fresh; ends no-such-class; assert_eq "a class that is not in the list" 64 "$RC"; nothing "an unknown class"

echo "a text that may not leave"
fresh commit; echo "ask @someone about it" > "$FX/title"; ends ci-failed no
assert_eq "the title of the issue mentions an account: a plain title" "0 Stopped run of issue 5 (#5)" "$RC $(prs '.[0].title')"
fresh; mkdir -p .github; echo "* @o/team" > .github/CODEOWNERS; git add .github; git commit -q -m "chore: owners"; git push -q origin HEAD:main 2> /dev/null; ends blocked
assert_eq "a CODEOWNERS file does not hold a draft back" "0 true" "$RC $(prs '.[0].draft')"

echo "GitHub does not answer"
fresh commit; touch "$FX/lost"; ends ci-failed no; assert_eq "the answer was lost: found, not opened twice" "0 1" "$RC $(prs length)"
fresh commit; touch "$FX/down"; ends ci-failed no; assert_eq "nothing can be written: pending" "5 Delivery pending: ci-failed" "$RC ${LAST%% —*}"; nothing "pending"
assert_eq "… and kept here, unseen by git" "ci-failed " "$(jq -r .reason .claude/.idd/state/idd-all-delivery-5.json) $(git status --porcelain)"
rm "$FX/down"; go retry; assert_eq "retry sends it once" "0 1 ci-failed gone" "$RC $(prs length) $(got .reason) $([ -e .claude/.idd/state/idd-all-delivery-5.json ] && echo kept || echo gone)"
fresh commit; touch "$FX/no-draft"; ends ci-failed no; assert_eq "a repository without drafts: pending, never an ordinary one" "5 none" "$RC $(prs length)"
fresh commit; ends ci-failed no; jq '.[0].user.login = "other"' "$FX/prs.json" > "$W/j"; cp "$W/j" "$FX/prs.json"; ends ci-error no
assert_eq "an open pull request of another account is left alone" "3 ci-failed 1" "$RC $(got .reason) $(prs length)"

echo "the code is in another repository"
fresh commit; mv "$W/o/r.git" "$W/o/code.git"; git remote set-url origin "$W/o/code.git"; go stop --path PR --branch "$B" --reason ci-failed --security no --code-repo o/code --workboard-item item-7 --workboard-revision 3
assert_eq "the pull request is there, and names the issue in full" "0 https://github.com/o/code/pull/1 Refs o/r#5 https://github.com/o/r/issues/5 o/code item-7" \
  "$RC $(prs '.[0].html_url') $(body | head -1) $(got '[.issue.url, .code_repo, .workboard.item] | join(" ")')"

echo "Phase 5 and the close stage"
fresh commit; git push -q origin "$B" 2> /dev/null
text() { printf 'Refs #5\n\n## Verification\nVerify gate clean — see the report. /idd-all merges this PR next if CI and the close-stage guardrails pass.\n' \
  | python3 "$D" section --cwd "$W/c" --repo o/r --issue 5 --branch "$B" --default main "$@"; }
word() { text "$@" | python3 "$D" read | jq -r '"\(.reason)/\(.outcome)"'; }
assert_eq "clean" "to-close-stage/running" "$(word --verify clean --review no)"
assert_eq "clean, --review" "review/waiting" "$(word --verify clean --review yes)"
assert_eq "clean, a setting of the repository" "repo-setting/waiting" "$(word --verify clean --review setting)"
assert_eq "not clean" "findings-left/waiting" "$(word --verify not_clean --review no)"
assert_eq "a row for the maintainer" "needs-decision/waiting" "$(word --verify "clean, with something a person has to settle" --review no)"
assert_eq "a stop mode that does not merge" "stop-mode/waiting" "$(word --verify clean --review no --mode early --merge no)"
assert_eq "the section says nothing that leaves the merge to a person, or the other way round (#940)" "" "$(text --verify clean --review no \
  | python3 -I -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import openpr; print(openpr.waits(sys.stdin.read()))' "$PLUGIN/scripts/lib")"
python3 -I "$PLUGIN/scripts/run-questions.py" begin --repo o/r --replace yes > /dev/null; FIRST="$(text --verify clean --review no)"
printf 'May this text go out?\n' | python3 -I "$PLUGIN/scripts/run-questions.py" ask --site pr-check --issue 5 --subject pr-check-1 > /dev/null; sleep 1
assert_eq "the same state is the same text, also after pr-check asked about it" "$FIRST" "$(text --verify clean --review no)"
after() { # the result of the close stage → the class the receipt has then
  text --verify clean --review no > "$W/b"
  jq -n --rawfile b "$W/b" --arg h "$B" '[{number: 1, title: "T", body: $b, draft: false, state: "closed", user: {login: "me"}, html_url: "https://github.com/o/r/pull/1", head: {ref: $h, repo: {id: 1}}, base: {ref: "main", repo: {id: 1}}}]' > "$FX/prs.json"
  mkdir -p .claude/.idd/state; printf '%s' "$1" > .claude/.idd/state/idd-all-result-5.json; go update --branch "$B" ${2:+--closed "$2"}; echo "$RC $(got .reason)"; }
stopped() { after "{\"status\": \"stopped\", \"pr\": 1, \"reason\": \"$1\"${2:-}}"; }
assert_eq "merged and closed" "0 merged-and-closed" "$(after '{"status": "merged", "pr": 1}' yes)"
assert_eq "merged, still open" "0 close-unfinished" "$(after '{"status": "merged", "pr": 1}')"
assert_eq "--review" "0 review" "$(stopped "--review: the run stays at verified (no merge, no close)")"
assert_eq "a failed check" "0 ci-failed" "$(stopped "guardrail 2 (CI checks) — failed: build" ', "rerun": "person"')"
assert_eq "checks without an answer" "0 ci-unfinished" "$(stopped "guardrail 2 (CI checks) — still waiting after 60 minute(s): build")"
assert_eq "the gate" "0 verify-not-accepted" "$(stopped "guardrail 1 (verify gate) — not_clean: 2 rows")"
assert_eq "behind" "0 branch-behind" "$(stopped "the branch is behind main (new commits landed during the run)")"
assert_eq "a question" "0 unanswered-question" "$(stopped "question q1 (clarify) about what the issue means has no answer: x — the run stays at verified")"
assert_eq "somebody commented" "0 someone-else" "$(stopped "alice commented on the issue (or edited a comment) after the run began")"
assert_eq "what no line knows" "0 other" "$(stopped "a secret sentence of an error")"
assert_eq "… whose words do not reach the pull request" 0 "$(body | grep -c 'secret sentence')"
assert_grep "the text above the receipt stays" "## Verification" "$(body)"
rm -rf .claude; go update --branch "$B"; assert_eq "no close stage ran: nothing changes" "0 other" "$RC $(got .reason)"

echo "a draft that passed verify"
fresh commit; ends ci-failed no; go ready --branch "$B"; assert_eq "it becomes ready" "0 false" "$RC $(prs '.[0].draft')"

echo "a cloud session"
fresh commit; export CLAUDE_CODE_REMOTE=true
ends ci-error no; assert_eq "pushed through the publish gate, and a draft" "0 true pushed" "$RC $(prs '.[0].draft') $(there)"
go ready --branch "$B"; assert_eq "the draft mark needs GraphQL: it stays, and a person is told" "5 true" "$RC $(prs '.[0].draft')"
fresh; ends premise-in-doubt; assert_eq "no commit: a draft with the receipt" "0 premise-in-doubt false" "$RC $(got '[.reason, .changes] | join(" ")')"
fresh commit; ends verify-unfinished yes; assert_eq "a security finding holds the session too" "3 security" "$RC $(sed -n 's/^kind=//p' "$W/hold")"; nothing "cloud security"
fresh commit; printf 'kind=show-first\nreason=x\n' > "$W/hold"; ends ci-error no; assert_eq "a show-first hold" "3 Delivery withheld: show-first" "$RC ${LAST%% —*}"; nothing "show-first"
unset CLAUDE_CODE_REMOTE

echo "the branch that only carries a receipt"
fresh; ends blocked; git fetch -q origin; go branch; assert_eq "the next run goes on with it" "$B" "$OUT"
work b.txt; git push -q origin "$B" 2> /dev/null; git fetch -q origin; go branch; assert_eq "one that holds work is not one" "" "$OUT"
print_summary
