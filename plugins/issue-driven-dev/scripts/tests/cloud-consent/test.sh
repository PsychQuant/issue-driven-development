#!/usr/bin/env bash
# Test: in a cloud session, a person's approval during a /idd-all run counts only with the consent in the question list
# (#918, idd_cloud_released): gh-egress.sh --shown, publish-gate.sh --person-approved and --shown, keep-commits.sh
# --person-approved. CLAUDE_CODE_SESSION_ATTENDED=1 is set throughout: it is necessary, and not enough.
# spectra-scenario: cloud-session-runtime / An approval in a run needs the consent in the question list
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
RQ="$PLUGIN/scripts/run-questions.py"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
export IDD_CLOUD_HOLD="$W/hold" IDD_TEST_ORIGIN_ROOT="$W" IDD_RUNS_DIR="$W/runs" CLAUDE_CODE_SESSION_ID=s-1
export CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1
unset IDD_ALL_UNATTENDED IDD_GH_BIN GH_TOKEN
. "$PLUGIN/scripts/lib/cloud-session.sh"
mkdir -p "$W/bin" "$W/o"
printf '#!/usr/bin/env bash\necho "$*" >> "%s/calls"\ncase "$*" in *default_branch*) echo main;; *) echo https://github.com/o/r/issues/5;; esac\n' "$W" > "$W/bin/gh"; chmod +x "$W/bin/gh"; export PATH="$W/bin:$PATH"
O="$W/o/r.git"; C="$W/clone"; git_fixture_init "$O" --bare -b main; git_fixture_init "$C" -b main; cd "$C" || exit 1
git remote add origin "$O"; git commit -q --allow-empty -m base; git push -q origin main 2> /dev/null
git checkout -q -b idd/7-x; git commit -q --allow-empty -m "feat: x (#7)"; TIP="$(git rev-parse HEAD)"

export TMPDIR="$W/tmp"; mkdir "$TMPDIR"   # the mark of a run that could not write its list goes there
run_begins() { LIST="$(python3 -I "$RQ" begin --repo o/r | sed -n 's/^→ questions: //p')"; }
asked() { printf 'May this leave?\n' | python3 -I "$RQ" ask --site "$1" --issue 7 --subject "$2" > /dev/null; }
says() { echo "$1, go" | python3 -I "$RQ" answer --id "${2:-q1}" --consent "$1" > /dev/null; }
# each door: what it lets out is tried with an approval the person is said to have given
printf 'the whole text\n' > "$W/body"; : > "$W/none"; printf 'a title' > "$W/title"
TEXT="$(idd_cloud_shown_sum "$W/none" "$W/body")"; PR="$(idd_cloud_shown_sum "$W/title" "$W/body")"
post() { : > "$W/calls"; bash "$PLUGIN/scripts/gh-egress.sh" comment 5 --repo o/r --body-file "$W/body" --shown "$TEXT" --scrub-attested warn > /dev/null 2> "$W/err"
  echo "$? $(grep -c comments "$W/calls")"; }
gate() { bash "$PLUGIN/scripts/publish-gate.sh" --cwd "$C" --issue 7 --branch idd/7-x --repo o/r --sha "$TIP" --person-approved "$TIP" "$@" > /dev/null 2> "$W/err"; echo $?; }
pr() { gate --title-file "$W/title" --body-file "$W/body" --shown "$PR"; }
keep() { git config --local branch.idd/7-x.iddwithheld "$TIP"
  bash "$PLUGIN/scripts/keep-commits.sh" --cwd "$C" --issue 7 --branch idd/7-x --security no --person-approved "$TIP" > /dev/null 2> "$W/err"
  echo "$? $(git -C "$O" rev-parse -q --verify refs/heads/idd/7-x || echo none)"; }
hold() { idd_cloud_hold_set show-first "an outsider commented"; }

hold
assert_eq "no run: an approval counts, as before" "0 1 0 0" "$(post) $(gate) $(pr)"
echo "gh-egress"
run_begins; assert_eq "a run, nobody was asked: refused" "17 0" "$(post)"
asked cloud-post "$TEXT"; assert_eq "asked, no answer: refused" "17 0" "$(post)"
says no; assert_eq "the person said no: refused" "17 0" "$(post)"
says yes; assert_eq "agreed: posted" "0 1" "$(post)"
printf 'another text\n' > "$W/body"; TEXT="$(idd_cloud_shown_sum "$W/none" "$W/body")"; assert_eq "the text changed: refused" "17 0" "$(post)"
printf 'the whole text\n' > "$W/body"; TEXT="$(idd_cloud_shown_sum "$W/none" "$W/body")"
assert_eq "agreed, but the session is not attended: refused" "17 0" "$(CLAUDE_CODE_SESSION_ATTENDED=0 post)"
cp "$LIST" "$W/keep"; printf '{' > "$LIST"; assert_eq "a list that cannot be read: refused" "17 0" "$(post)"; cp "$W/keep" "$LIST"

echo "publish-gate"
asked cloud-push "$TIP"; assert_eq "the commit: no answer" "3" "$(gate)"
says yes q2; assert_eq "the commit: agreed" "0" "$(gate)"
assert_eq "the pull request text: nobody was asked" "3" "$(pr)"
asked cloud-push "$PR"; says yes q3; assert_eq "the pull request text: agreed" "0" "$(pr)"
git commit -q --allow-empty -m "feat: y (#7)"; TIP="$(git rev-parse HEAD)"; assert_eq "another commit: refused" "3" "$(gate)"

echo "keep-commits"
idd_cloud_hold_clear; assert_eq "nobody agreed to this commit: not pushed" "3 none" "$(keep)"
asked cloud-push "$TIP"; assert_eq "no answer: not pushed" "3 none" "$(keep)"
cp "$LIST" "$W/keep"; python3 -I "$RQ" end > /dev/null; assert_eq "the run ended without an answer: not pushed" "3 none" "$(keep)"; cp "$W/keep" "$LIST"
says yes q4; assert_eq "agreed: pushed" "0 $TIP" "$(keep)"

echo "a run without a list"
hold; rm -rf "$W/runs"; . "$PLUGIN/scripts/lib/unattended-state.sh"; mark_unattended "$C" idd-all
assert_eq "the marker of a run and no list: refused" "17 0 3" "$(post) $(gate)"
clear_unattended "$C"; assert_eq "no marker: as before" "0 1" "$(post)"
: > "$W/runs"; python3 -I "$RQ" begin --repo o/r > /dev/null 2>&1; rm "$W/runs"   # the list could not be written, and the run works in another clone
assert_eq "the list could not be written, and no marker is here: refused" "17 0 3" "$(post) $(gate)"
python3 -I "$RQ" end > /dev/null; assert_eq "that run is over: as before" "0 1" "$(post)"
assert_eq "a session without an id: refused" "17 0" "$(unset CLAUDE_CODE_SESSION_ID; post)"
print_summary
