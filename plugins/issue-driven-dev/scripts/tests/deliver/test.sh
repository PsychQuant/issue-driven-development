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
ends() { # class [--security] [step]
  local at="${3:-}"; [ -n "$at" ] || case "$1" in blocked|open-question|premise-*) at=diagnose ;; ci-*) at=ci ;; verify-*) at=verify ;; review-request) at=merge ;; *) at=implement ;; esac
  go stop --path PR --branch "$B" --reason "$1" --security "${2-unverified}" --stage "$at" ${4:+--person-approved "$4"}; }
set_pr() { jq "$1" "$FX/prs.json" > "$W/j" && cp "$W/j" "$FX/prs.json"; }
waits() { python3 -I -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import openpr; print(openpr.waits(sys.stdin.read()))' "$PLUGIN/scripts/lib"; }
at_origin() { git -C "$W/o/r.git" rev-parse "refs/heads/$B"; }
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
fresh commit; go stop --path PR --reason ci-timeout --stage ci --security no; assert_eq "a lost branch name is found" "0 $B" "$RC $(prs '.[0].head.ref')"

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
fresh commit; go stop --path direct-commit --stage ci --reason ci-failed --security no; assert_eq "a run without pull requests" "3 → Delivery: none" "$RC ${LAST%% —*}"; nothing "direct-commit"
fresh; ends no-such-class; assert_eq "a class that is not in the list" 64 "$RC"; nothing "an unknown class"

for l in "Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>"; do fresh; echo w > w.txt; git add w.txt; git commit -q -m "feat: w (#5)" -m "$l"; ends ci-failed no; assert_eq "the trailer of Claude Code holds nothing back" "0 1" "$RC $(prs length)"; done
fresh commit; git checkout -q main; mkdir -p .github; echo "see /home/someone/x" > .github/w.yml; git add .github; GIT_AUTHOR_EMAIL=b@example.test git commit -q -m "chore: other"; git push -q origin main 2> /dev/null; git checkout -q "$B"
git push -q origin "$B" 2> /dev/null; git merge -q --no-edit main; ends ci-failed no; assert_eq "what the default branch brought in is not this run's" "0 1" "$RC $(prs length)"
fresh commit; mkdir -p .github; echo x > .github/w.yml; git add .github; git commit -q -m "ci: w (#5)"; ends ci-failed no; T=$(git rev-parse HEAD)
assert_eq "its own change below .github/ is held back" "3 Delivery withheld: privacy" "$RC ${LAST%% —*}"; nothing "… kept here"; assert_grep "… and the line says how a person goes on" "--person-approved $T" "$LAST"
RQ() { python3 -I "$PLUGIN/scripts/run-questions.py" "$@"; }
ask() { RQ begin --repo o/r --replace yes > /dev/null; printf 'May it go out?\n' | RQ ask --site "$1" --issue 5 --subject "$2" > /dev/null; ID=$(jq -r '.questions[-1].id' "$(ls -t "$IDD_RUNS_DIR"/*.json | grep -v 's-1.json' | head -1)"); [ -z "${3:-}" ] || echo "$3" | RQ answer --id "$ID" --consent "$3" > /dev/null; }
ask cloud-push "$T"; ends ci-failed no "" "$T"; assert_eq "… no answer: still held back" 3 "$RC"
ask cloud-push "$T" yes; ends ci-failed no "" "$T"; assert_eq "… agreed to this commit: delivered" "0 1" "$RC $(prs length)"
fresh commit; ask pr-check x no; ends review-request no; assert_eq "a person said no: no draft either" "3 Delivery withheld: declined" "$RC ${LAST%% —*}"; nothing "declined"
fresh commit; ask pr-check x; ends review-request no; assert_eq "nobody answered: a draft" "0 true" "$RC $(prs '.[0].draft')"; RQ end > /dev/null
fresh commit; git push -q origin "$B" 2> /dev/null; WAS=$(at_origin); echo "see /home/someone/x" > p.txt; git add p.txt; git commit -q -m "feat: p (#5)"; git update-ref "refs/remotes/origin/$B" HEAD; ends ci-failed no
assert_eq "what origin has is asked of origin, not of the tracking ref" "3 $WAS" "$RC $(at_origin)"
ends verify-unfinished yes; assert_grep "a security finding after a push: the line says that the commits are out" "on origin already, at ${WAS:0:12}" "$LAST"

echo "a text that may not leave"
fresh commit; echo "mail someone@example.test" > "$FX/title"; ends ci-failed no; assert_eq "private text in the title of the issue: a plain title" "0 Stopped run of issue 5 (#5)" "$RC $(prs '.[0].title')"
fresh commit; RQ begin --repo o/r --replace yes > /dev/null; printf 'Is /home/someone/x right?\ndefault: yes\n' | RQ ask --site clarity-row --issue 5 > /dev/null; ends open-question; RQ end > /dev/null
assert_eq "private text in a question: the question stays out" "0 0" "$RC $(body | grep -c someone)"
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
WAS=$(at_origin); work c.txt; ends ci-error no; assert_eq "… and gets no new commit" "3 $WAS" "$RC $(at_origin)"; assert_grep "… the line says what is on origin" "on origin already, at ${WAS:0:12}" "$LAST"
fresh commit; ends ci-failed no; set_pr '.[0].state = "closed"'; WAS=$(at_origin); work c.txt; ends ci-error no
assert_eq "a pull request a person closed is not opened again" "3 Delivery withheld: closed-by-person 1 $WAS" "$RC ${LAST%% —*} $(prs length) $(at_origin)"

echo "the code is in another repository"
fresh commit; mv "$W/o/r.git" "$W/o/code.git"; git remote set-url origin "$W/o/code.git"; go stop --path PR --branch "$B" --stage ci --reason ci-failed --security no --code-repo o/code --workboard-item item-7 --workboard-revision 3
assert_eq "the pull request is there, and names the issue in full" "0 https://github.com/o/code/pull/1 Stopped run of issue o/r#5 Refs o/r#5 https://github.com/o/r/issues/5 o/code item-7" \
  "$RC $(prs '.[0].html_url') $(prs '.[0].title') $(body | head -1) $(got '[.issue.url, .code_repo, .workboard.item] | join(" ")')"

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
assert_eq "a setting of the repository (#460)" "0 repo-setting" "$(stopped "repository setting — auto_merge is false in .claude/.idd/repo.json on origin/main: not merging; the run stays at verified, and a person merges")"
assert_eq "what no line knows" "0 other" "$(stopped "a secret sentence of an error")"
assert_eq "… whose words do not reach the pull request" 0 "$(body | grep -c 'secret sentence')"
assert_grep "the text above the receipt stays" "## Verification" "$(body)"
rm -rf .claude; go update --branch "$B"; assert_eq "no close stage ran: nothing changes" "0 other" "$RC $(got .reason)"

echo "a draft that passed verify"
refreshed() { body | python3 "$D" section --cwd "$W/c" --repo o/r --issue 5 --branch "$B" --default main --verify clean --review no > "$W/b"; jq --rawfile b "$W/b" '.[0].body = $b' "$FX/prs.json" > "$W/j"; cp "$W/j" "$FX/prs.json"; }
fresh commit; ends ci-failed no; refreshed; assert_eq "the receipt of Phase 5 still says that it is a draft" "to-close-stage true opened" "$(got '[.reason, .draft, .drafted] | join(" ")')"
go ready --branch "$B"; assert_eq "it becomes ready, and the receipt says so" "0 false false" "$RC $(prs '.[0].draft') $(got .draft)"
fresh commit; ends ci-failed no; gh pr ready 1; gh pr ready 1 --undo; refreshed; go ready --branch "$B"
assert_eq "a person made it a draft again: it stays one" "5 true" "$RC $(prs '.[0].draft')"
fresh commit; ends ci-failed no; set_pr '.[0].body = "Refs #5"'; ends ci-failed no; go ready --branch "$B"
assert_eq "a draft of a person, also after a stop wrote a receipt into it: it stays one" "5 true true null" "$RC $(prs '.[0].draft') $(got '[.draft, .drafted] | map(tostring) | join(" ")')"

echo "unfinished work and a pull request that is ready"
ready_pr() { fresh commit; git push -q origin "$B" 2> /dev/null; text --verify clean --review no > "$W/b"
  jq -n --rawfile b "$W/b" --arg h "$B" '[{number: 1, title: "T", body: $b, draft: false, state: "open", user: {login: "me"}, html_url: "https://github.com/o/r/pull/1", head: {ref: $h, repo: {id: 1}}, base: {ref: "main", repo: {id: 1}}}]' > "$FX/prs.json"; work c.txt; }
ready_pr; assert_eq "(its text promises the merge)" "" "$(body | waits)"; ends ci-failed no
assert_eq "it becomes a draft, with the new commit" "0 true true $(git rev-parse HEAD)" "$RC $(prs '.[0].draft') $(got .draft) $(at_origin)"
assert_eq "… and nothing in it promises the merge" 0 "$(body | grep -c 'merges this PR next')"
go ready --branch "$B"; assert_eq "… and a run that passes verify takes that mark off" "0 false" "$RC $(prs '.[0].draft')"
ready_pr; touch "$FX/no-undo"; ends ci-failed no; assert_eq "one that cannot become a draft: the text leaves it to a person, and the receipt says what it is" "0 false false" "$RC $(prs '.[0].draft') $(got .draft)"
assert_grep "… in the words a rest run knows" "a person decides" "$(body | waits)"
owned() { ready_pr; git checkout -q main; echo "/c.txt @alice" > CODEOWNERS; git add CODEOWNERS; git commit -q -m owners; git push -q origin main 2> /dev/null; git checkout -q "$B"; WAS=$(at_origin); }
owned; touch "$FX/no-undo"; ends ci-failed no; assert_eq "… and a path with an owner: nothing is pushed (#982)" "3 Delivery withheld: show-first $WAS" "$RC ${LAST%% —*} $(at_origin)"
owned; ends ci-failed no; assert_eq "… as a draft it asks no owner" "0 true" "$RC $(prs '.[0].draft')"

echo "where the run stopped"
fresh commit; ends other no merge; assert_eq "the step is the one that was given" "merge merge,close" "$(got '[.stage, (.not_done | join(","))] | join(" ")')"
assert_eq "… and verify is asked for" "not readable" "$(got .verify.state)"
fresh commit; ends ci-not-configured no implement; assert_eq "the same class at another step" "implement not_run" "$(got '[.stage, .verify.state] | join(" ")')"
go stop --path PR --branch "$B" --reason other --security no; assert_eq "no step: a wrong call" 64 "$RC"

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
go branch --branch "$B"; assert_eq "… nor the local one" "" "$OUT"; fresh; ends blocked; go branch --branch "$B"; assert_eq "a local one that holds only a receipt" "$B" "$OUT"
print_summary
