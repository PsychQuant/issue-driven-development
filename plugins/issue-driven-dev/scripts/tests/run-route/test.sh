#!/usr/bin/env bash
# run-route — a chain, and the Action items of /idd-all, know a meeting from a verify FAIL (#384).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
W=$(git_fixture_mktemp) || exit 1
mkdir "$W/bin"; export FIX="$W/fix"; mkdir "$FIX"
cat > "$W/bin/gh" <<'GH'
#!/usr/bin/env bash
# the Diagnosis of an issue is $FIX/<n>; no such file: GitHub does not answer. The body is for Phase 6.
# $FIX/<n>.body is the whole issue body, else $FIX/phase its phase. $FIX/<n>.html is the verify report of the issue, as GitHub renders it (#891).
case "$2" in
  user) echo o ;;
  graphql) echo '{"data": {"node": {"isMinimized": false}}}' ;;
  repos/o/r) echo main ;;
  repos/o/r/issues/*/comments) n="${2%/comments}"; n="${n##*/}"; [ -f "$FIX/$n" ] || exit 1
    [ -f "$FIX/$n.html" ] || : > "$FIX/$n.html"
    jq -Rs --rawfile html "$FIX/$n.html" --arg n "$n" '[{body: ., author_association: "OWNER", login: "o"}]
      + (if $html == "" then [] else [{body: "## Verify: #\($n)", author_association: "OWNER", login: "o", id: 77, node_id: "N", body_html: $html,
           html_url: "https://github.com/o/r/issues/\($n)#issuecomment-77", created_at: "2026-12-01T00:00:00Z", updated_at: "2026-12-01T00:00:00Z"}] end)' < "$FIX/$n" ;;
  repos/o/r/issues/*) [ ! -f "$FIX/${2##*/}.body" ] || { cat "$FIX/${2##*/}.body"; exit 0; }
    printf '## Problem\n\nx\n\n---\n\n## Current Status\n\n**Phase**: %s\n**Last updated**: today\n' "$(cat "$FIX/phase" 2>/dev/null || echo diagnosed)" ;;
  *) exit 1 ;;
esac
GH
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/bin/gh"; export PATH="$W/bin:$PATH"
diagnosis() { printf '## Diagnosis\n\n### Type\n%s\n' "$2" > "$FIX/$1"; }
R="$W/r"; git_fixture_init "$R" -b main; git -C "$R" config user.email d@example.test; git -C "$R" config user.name D
echo a > "$R/a"; git -C "$R" add a; git -C "$R" commit -qm a; git -C "$R" update-ref refs/remotes/origin/main HEAD; git -C "$R" checkout -q -b idd/5-x
commit() { git -C "$R" commit -q --allow-empty -m "$1" ${2:+-m "$2"}; }
route() { bash "$PLUGIN/scripts/run-route.sh" --cwd "$R" --repo o/r --issue "$1" --base main; }

# spec-example: idd-all-chain / the route a run took
diagnosis 5 meeting; diagnosis 6 bug; diagnosis 7 meeting; diagnosis 8 meeting; diagnosis 9 meeting
commit "feat: x (#7)"; commit "feat: y" "Refs #8"; commit "chore: record the attachment manifest of a meeting issue (#9)" "Refs #9"
commit "feat: z (#55)" "see #5 for why"
assert_eq "a meeting, no commit of it (others name #55 and mention #5)" meeting "$(route 5)"
assert_eq "a bug without a commit" other "$(route 6)"
assert_eq "implemented, and its Diagnosis now says meeting" code "$(route 7)"
assert_eq "implemented, named in the body of the commit" code "$(route 8)"
assert_eq "only the manifest of a meeting was committed" meeting "$(route 9)"
assert_eq "GitHub does not answer" unknown "$(route 10)"
assert_eq "no repository" unknown "$(bash "$PLUGIN/scripts/run-route.sh" --cwd "$W/none" --repo o/r --issue 5 --base main)"
assert_eq "without --base: origin's default branch" code "$(bash "$PLUGIN/scripts/run-route.sh" --cwd "$R" --repo o/r --issue 7)"

echo "run-route: how the run of one issue of a chain ended (chain-outcome.sh)"
# what chain-queue.py does with each answer is in tests/chain, group outcome
KEY=branch.idd/5-x.iddwithheld; held() { git -C "$R" config --local --get-all "$KEY" | sort -u | tr '\n' ' '; }
free() { git -C "$R" config --local --unset-all "$KEY" 2>/dev/null; }
ended() { # issue phase → the outcome; BEFORE: the commit its run began at
  printf '%s' "$2" > "$FIX/phase"
  OUT=$(bash "$PLUGIN/scripts/chain-outcome.sh" --cwd "$R" --repo o/r --issue "$1" --base main --branch idd/5-x \
    --before "${BEFORE-$(git -C "$R" rev-parse HEAD)}" --security-left "${SEC-no}" 2>&1); printf '%s\n' "$OUT" | sed -n '1s/ .*//p'
}
assert_eq "a meeting" meeting "$(ended 5 diagnosed)"
assert_eq "… also when the phase of its body was not synced" meeting "$(ended 5 '')"
assert_eq "a bug that stopped at diagnosed is a failure" failed "$(ended 6 diagnosed)"
assert_eq "needs-fix is a failure, whatever its Diagnosis says now" failed "$(ended 7 needs-fix)"
assert_eq "GitHub does not answer: a failure, not a meeting" failed "$(ended 10 diagnosed)"

# spec-example: idd-all-chain / which verify FAIL lets a chain go on
echo "run-route: a verify FAIL that left In-scope fixes only (#891)"
HEAD_SHA=$(git -C "$R" rev-parse HEAD); OTHER_SHA=1111111111111111111111111111111111111111
verified_as() { # "counts" coverage commit [severity finding action]... → the verify report of #6, with verdict FAIL
  { printf '<h2>Verify: #6</h2><p>5 / 5 reviewers completed</p><p><strong>FAIL</strong> — %s</p><p>%s requirements addressed</p>' "$1" "$2"
    printf '<p><strong>Reviewed</strong>: <code>%s..%s</code></p>' "$OTHER_SHA" "$3"
    printf '<table><thead><tr><th>#</th><th>Severity</th><th>Finding</th><th>Source</th><th>Action</th></tr></thead><tbody>'
    shift 3; local k=3
    while [ "$#" -gt 0 ]; do k=$((k + 1)); printf '<tr><td>%s</td><td>%s</td><td>%s</td><td>da</td><td>%s</td></tr>' "$k" "$1" "$2" "$3"; shift 3; done
    printf '</tbody></table>'; } > "$FIX/6.html"; }
WENT=open; HALTED=failed; PASSED=verified
chain_after() { # name want [phase [what is withheld]]
  free; assert_eq "$1" "$2" "$(ended 6 "${3-needs-fix}")"
  [ "$#" -lt 4 ] || assert_eq "… withheld: ${4:-nothing}" "$4" "$(held)"; }
ONE="0 blocking, 1 in-scope fix, 0 follow-up"; ROW=(MEDIUM "the message names no file" "In-scope fix")
verified_as "$ONE" "2 / 2" "$HEAD_SHA" LOW "a comma" "In-scope fix"
chain_after "0 Blocking, one LOW In-scope fix: the chain goes on" "$WENT"
verified_as "$ONE" "2 / 2" "$HEAD_SHA" "${ROW[@]}"
chain_after "0 Blocking, one MEDIUM In-scope fix: the chain goes on" "$WENT"
ended 6 needs-fix > /dev/null
assert_grep "… and the open row is named, with the report" "row 4 (MEDIUM): the message names no file — https://github.com/o/r/issues/6#issuecomment-77" "$OUT"
chain_after "… not when the phase was not synced" "$HALTED" implemented ""
verified_as "$ONE" "2 / 2" "$OTHER_SHA" "${ROW[@]}"; chain_after "… not on a report of another commit" "$HALTED"
# spectra-scenario: idd-all-chain / a security vulnerability is left / which rows keep the branch in the clone
verified_as "$ONE" "2 / 2" "$HEAD_SHA" "${ROW[@]}"
SEC=yes; chain_after "0 Blocking, and the open row is a security vulnerability: a failure" "$HALTED" needs-fix "#6 "
for p in implemented "" verified; do chain_after "… with the phase '$p'" "$HALTED" "$p" "#6 "; done
# spectra-scenario: idd-all-chain / a security vulnerability is left / which runs without an answer keep the branch in the clone
SEC=""; chain_after "… also when nobody said whether it is one" "$HALTED" needs-fix "#6 "
for p in implemented "" verified; do chain_after "… with the phase '$p'" "$HALTED" "$p" "#6 "; done
verified_as "$ONE, 1 needs decision" "2 / 2" "$HEAD_SHA" "${ROW[@]}" HIGH b "Needs decision"
SEC=yes; chain_after "the row a maintainer has to answer is one" "$HALTED" needs-fix "#6 "
assert_grep "… and that row is asked about too" "Blocking, In-scope fix and Needs" "$(grep "SECURITY_LEFT=''" "$PLUGIN/skills/idd-all/SKILL.md")"
SEC=""; verified_as "$ONE" "2 / 2" "$OTHER_SHA" "${ROW[@]}"; chain_after "a report of another commit" "$HALTED" implemented "#6 "
rm "$FIX/6.html"; BEFORE=$OTHER_SHA; chain_after "no report, and the run made a commit" "$HALTED" implemented "#6 "
BEFORE=""; chain_after "… or it is not known where it began" "$HALTED" diagnosed "#6 "
unset BEFORE; chain_after "stopped before any commit" "$HALTED" diagnosed ""
mv "$FIX/6" "$W/6"; chain_after "… and GitHub does not answer" "$HALTED" diagnosed "#6 "; mv "$W/6" "$FIX/6"
verified_as "$ONE" "2 / 2" "$HEAD_SHA" "${ROW[@]}"; chain_after "no commit, and a verify report that is not clean" "$HALTED" diagnosed "#6 "
commit "fix: w (#6)"; HEAD_SHA=$(git -C "$R" rev-parse HEAD); rm "$FIX/6.html"
chain_after "no new commit, and the branch has one of the issue" "$HALTED" implemented "#6 "
free; assert_eq "a meeting that made no report" "meeting " "$(ended 5 diagnosed) $(held)"; unset SEC

# spectra-scenario: idd-all-chain / the issue body says verified and the commit is not / when a chained issue counts as verified
echo "run-route: a verified phase counts with a clean gate only (#891)"
passed() { verified_as "$@"; sed 's/<strong>FAIL/<strong>PASS/' "$FIX/6.html" > "$W/h"; mv "$W/h" "$FIX/6.html"; }
NONE="0 blocking, 0 in-scope fix, 0 follow-up"
passed "$NONE" "2 / 2" "$HEAD_SHA"; chain_after "a PASS about HEAD" "$PASSED" verified ""
SEC=""; chain_after "… nobody has to say anything about its rows" "$PASSED" verified ""
SEC=yes; chain_after "… unless a LOW row left in it is a security vulnerability" "$HALTED" verified "#6 "; unset SEC
chain_after "a PASS about HEAD, and the phase was not synced" "$HALTED" implemented ""
SEC=""; passed "$NONE" "2 / 2" "$OTHER_SHA"; chain_after "a PASS about another commit" "$HALTED" verified "#6 "
rm "$FIX/6.html"; chain_after "no report" "$HALTED" verified "#6 "; unset SEC
passed "$NONE" "2 / 2" "$HEAD_SHA"
body() { printf "$1" > "$FIX/6.body"; }   # a printf format
STATUS='## Current Status\n\n**Phase**: '
body "## Problem\n\n**Phase**: verified\n\n---\n\n${STATUS}needs-fix\n\n### Key Decisions\n- d\n"; chain_after "a line of the original text says verified, the status needs-fix" "$HALTED"
body "## Problem\n\n> **Phase**: needs-fix\n\n---\n\n${STATUS}verified\n**Last updated**: today\n\n### Key Decisions\n- **Phase**: created\n"; chain_after "the original text quotes another phase, the status says verified" "$PASSED"
body "**Phase**: verified\n"; chain_after "no status section" "$HALTED"
body "${STATUS}verified\n\n${STATUS}verified\n"; chain_after "two status sections" "$HALTED"
body "\140\140\140\n${STATUS}verified\n\140\140\140\n"; chain_after "a status section in a code block" "$HALTED"
rm "$FIX/6.body"; free
verified_as "$ONE" "1 / 2" "$HEAD_SHA" "${ROW[@]}"; chain_after "… not with a requirement that is not met" "$HALTED"
verified_as "1 blocking, 1 in-scope fix, 0 follow-up" "2 / 2" "$HEAD_SHA" "${ROW[@]}" HIGH b Blocking
chain_after "one Blocking row: a failure" "$HALTED"
verified_as "$ONE, 1 needs decision" "2 / 2" "$HEAD_SHA" "${ROW[@]}" MEDIUM b "Needs decision"
chain_after "a row waits for a maintainer: a failure" "$HALTED"
verified_as "0 blocking, 2 in-scope fix, 0 follow-up" "2 / 2" "$HEAD_SHA" "${ROW[@]}"
chain_after "the gate cannot read the report: a failure" "$HALTED"
rm "$FIX/6.html"
chain_after "no verify report: a failure" "$HALTED"; free; rm "$FIX/phase"

# spec-example: meeting-issue-type / the Action item after a change of type
echo "run-route: the Action items of /idd-all go by the route"
python3 - "$PLUGIN/skills/idd-all/SKILL.md" > "$W/items.sh" <<'PY'
import re, sys
print(next(b for b in re.findall(r'```bash\n(.*?)\n```', open(sys.argv[1], encoding='utf-8').read(), re.S) if 'MT_PAGES=' in b))
PY
for sh in bash zsh; do f=(); [ "$sh" = bash ] || f=(-f)
  items() { env -u SPAWNED_ISSUES CLAUDE_PLUGIN_ROOT="$PLUGIN" CWD="$R" GITHUB_REPO=o/r N="$1" INTERACTION=unattended "$sh" ${f[@]+"${f[@]}"} "$W/items.sh" 2>&1; }
  OUT="$(items 7)"; assert_grep "$sh: code whose Diagnosis turned meeting" "- #7: this run implemented it as code work" "$OUT"
  refute_grep "$sh: … is not said to have stopped at diagnosed" "stopped at diagnosed" "$OUT"
  assert_grep "$sh: a meeting keeps its item" "- #5: type=meeting — stopped at diagnosed (unattended)" "$(items 5)"
done
print_summary "run-route"
