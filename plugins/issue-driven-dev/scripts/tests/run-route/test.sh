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
# $FIX/<n>.later is a later Diagnosis by `reader`, a member who can only read (#1029). $FIX/<n>.body is the whole issue body, else $FIX/phase its phase. $FIX/<n>.html is the verify report of the issue, as GitHub renders it (#891).
case "$2" in
  user) echo o ;;
  repos/o/r/collaborators/reader/permission) echo '{"permission": "read"}' ;;
  graphql) echo '{"data": {"node": {"isMinimized": false}}}' ;;
  repos/o/r) echo main ;;
  repos/o/r/issues/*/comments) n="${2%/comments}"; n="${n##*/}"; [ -f "$FIX/$n" ] || exit 1
    [ -f "$FIX/$n.html" ] || : > "$FIX/$n.html"; [ -f "$FIX/$n.later" ] || : > "$FIX/$n.later"
    jq -Rs --rawfile html "$FIX/$n.html" --rawfile later "$FIX/$n.later" --arg n "$n" '[{body: ., author_association: "OWNER", login: "o"}]
      + (if $later == "" then [] else [{body: $later, author_association: "MEMBER", login: "reader"}] end)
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
echo a > "$R/a"; git -C "$R" add a; git -C "$R" commit -qm a; git -C "$R" update-ref refs/remotes/origin/main HEAD; git -C "$R" checkout -q -b idd/chain-5-x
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
diagnosis 11 bug; diagnosis 11.later meeting
assert_eq "a bug, and a member who can only read posted a Diagnosis of a meeting after it (#1029)" other "$(route 11)"
assert_eq "GitHub does not answer" unknown "$(route 10)"
assert_eq "no repository" unknown "$(bash "$PLUGIN/scripts/run-route.sh" --cwd "$W/none" --repo o/r --issue 5 --base main)"
assert_eq "without --base: origin's default branch" code "$(bash "$PLUGIN/scripts/run-route.sh" --cwd "$R" --repo o/r --issue 7)"

echo "run-route: the dispatch of the chain, as written"
awk '/# <<< phase-dispatch/{exit} on{print} /# >>> phase-dispatch/{on=1}' "$PLUGIN/skills/idd-all-chain/SKILL.md" > "$W/dispatch.sh"
assert_true "the dispatch was found" "[ \$(wc -l < '$W/dispatch.sh') -ge 20 ]"
# spectra-scenario: idd-all-chain / verify FAIL in one root subtree halts only that subtree / the queue after a sub-run of root 5 ended
# #5 and #6 are issues of root 5, #12 of root 12; CURRENT has ended with the phase in its body; BEFORE: the commit it began at
KEY=branch.idd/chain-5-x.iddwithheld; held() { git -C "$R" config --local --get-all "$KEY" | sort -u | tr '\n' ' '; }
free() { git -C "$R" config --local --unset-all "$KEY" 2>/dev/null; }
dispatch() { # shell current phase
  local f=(); [ "$1" = bash ] || f=(-f); printf '%s' "$3" > "$FIX/phase"
  CLAUDE_PLUGIN_ROOT="${OUTCOME_ROOT:-$PLUGIN}" CWD="$R" GITHUB_REPO=o/r DEFAULT=main CURRENT="$2" SEC="${SEC-no}" CLUSTER_BRANCH=idd/chain-5-x \
    PRE_HEAD="${BEFORE-$(git -C "$R" rev-parse HEAD)}" "$1" ${f[@]+"${f[@]}"} -c '
    declare -A PROCESSED FAIL_ROOTS ROOT_ID_MAP 2>/dev/null   # bash 3.2 has no such maps: the numbers then index plain arrays
    FAILED_ROOTS=""; CHAINED_ORDER=(); FAILED_AT=(); MEETINGS=(); CURRENT_ROOT=5
    ROOT_ID_MAP[5]=5; ROOT_ID_MAP[6]=5; ROOT_ID_MAP[12]=12; QUEUE=(6 12)
    F=$1; G=0; SECURITY_LEFT=$SEC
    for once in 1; do eval "$(cat "$F")"; G=1; done   # eval, not the dot command: zsh keeps a continue inside a sourced file
    echo "processed=${PROCESSED[$CURRENT]%%:*} queue=${QUEUE[*]} chained=${CHAINED_ORDER[*]} meetings=${MEETINGS[*]} went-on=$G" ' _ "$W/dispatch.sh" 2>&1 | tail -1
}
for sh in bash zsh; do
  assert_eq "$sh: a meeting fails nothing: its root's queue stays, and its spawns are read" "processed=meeting queue=6 12 chained= meetings=5 went-on=1" "$(dispatch "$sh" 5 diagnosed)"
  assert_eq "$sh: … also when the phase of its body was not synced" "processed=meeting queue=6 12 chained= meetings=5 went-on=1" "$(dispatch "$sh" 5 '')"
  assert_eq "$sh: a bug that stopped at diagnosed is a failure, as before" "processed=failed queue=12 chained= meetings= went-on=0" "$(dispatch "$sh" 6 diagnosed)"
  assert_eq "$sh: needs-fix is a failure, whatever its Diagnosis says now" "processed=failed queue=12 chained= meetings= went-on=0" "$(dispatch "$sh" 7 needs-fix)"
  assert_eq "$sh: GitHub does not answer: a failure, not a meeting" "processed=failed queue=12 chained= meetings= went-on=0" "$(dispatch "$sh" 10 diagnosed)"
done

# spec-example: idd-all-chain / which verify FAIL lets a root go on
echo "run-route: a verify FAIL that left In-scope fixes only (#891)"
HEAD_SHA=$(git -C "$R" rev-parse HEAD); OTHER_SHA=1111111111111111111111111111111111111111
verified_as() { # "counts" coverage commit [severity finding action]... → the verify report of #6, with verdict FAIL
  { printf '<h2>Verify: #6</h2><p>5 / 5 reviewers completed</p><p><strong>FAIL</strong> — %s</p><p>%s requirements addressed</p>' "$1" "$2"
    printf '<p><strong>Reviewed</strong>: <code>%s..%s</code></p>' "$OTHER_SHA" "$3"
    printf '<table><thead><tr><th>#</th><th>Severity</th><th>Finding</th><th>Source</th><th>Action</th></tr></thead><tbody>'
    shift 3; local k=3
    while [ "$#" -gt 0 ]; do k=$((k + 1)); printf '<tr><td>%s</td><td>%s</td><td>%s</td><td>da</td><td>%s</td></tr>' "$k" "$1" "$2" "$3"; shift 3; done
    printf '</tbody></table>'; } > "$FIX/6.html"; }
WENT="processed=open queue=6 12 chained=6 meetings= went-on=1"; HALTED="processed=failed queue=12 chained= meetings= went-on=0"
PASSED="processed=verified queue=6 12 chained=6 meetings= went-on=1"
chain_after() { # name want [phase [what is withheld]]
  local sh; for sh in bash zsh; do free; assert_eq "$sh: $1" "$2" "$(dispatch "$sh" 6 "${3-needs-fix}")"
    [ "$#" -lt 4 ] || assert_eq "$sh: … withheld: ${4:-nothing}" "$4" "$(held)"; done; }
ONE="0 blocking, 1 in-scope fix, 0 follow-up"; ROW=(MEDIUM "the message names no file" "In-scope fix")
verified_as "$ONE" "2 / 2" "$HEAD_SHA" LOW "a comma" "In-scope fix"
chain_after "0 Blocking, one LOW In-scope fix: the root goes on" "$WENT"
verified_as "$ONE" "2 / 2" "$HEAD_SHA" "${ROW[@]}"
chain_after "0 Blocking, one MEDIUM In-scope fix: the root goes on" "$WENT"
OUT=$(CLAUDE_PLUGIN_ROOT="$PLUGIN" CWD="$R" GITHUB_REPO=o/r DEFAULT=main CURRENT=6 CURRENT_ROOT=5 SECURITY_LEFT=no CLUSTER_BRANCH=idd/chain-5-x PRE_HEAD="" \
  bash -c 'for once in 1; do eval "$(cat "$1")"; done' _ "$W/dispatch.sh" 2>&1)
assert_grep "… and the open row is named, with the report" "row 4 (MEDIUM): the message names no file — https://github.com/o/r/issues/6#issuecomment-77" "$OUT"
chain_after "… not when the phase was not synced" "$HALTED" implemented ""
verified_as "$ONE" "2 / 2" "$OTHER_SHA" "${ROW[@]}"; chain_after "… not on a report of another commit" "$HALTED"
# spectra-scenario: idd-all-chain / a root is left with a security vulnerability / which rows keep the cluster branch in the clone
verified_as "$ONE" "2 / 2" "$HEAD_SHA" "${ROW[@]}"
SEC=yes; chain_after "0 Blocking, and the open row is a security vulnerability: the root is halted" "$HALTED" needs-fix "#6 "
for p in implemented "" verified; do chain_after "… with the phase '$p'" "$HALTED" "$p" "#6 "; done
# spectra-scenario: idd-all-chain / a root is left with a security vulnerability / which runs without an answer keep the cluster branch in the clone
SEC=""; chain_after "… also when nobody said whether it is one" "$HALTED" needs-fix "#6 "
for p in implemented "" verified; do chain_after "… with the phase '$p'" "$HALTED" "$p" "#6 "; done
verified_as "$ONE, 1 needs decision" "2 / 2" "$HEAD_SHA" "${ROW[@]}" HIGH b "Needs decision"
SEC=yes; chain_after "the row a maintainer has to answer is one" "$HALTED" needs-fix "#6 "
assert_grep "… and that row is asked about too" "Blocking, In-scope fix and Needs" "$(grep -B4 "^  SECURITY_LEFT=''" "$PLUGIN/skills/idd-all-chain/SKILL.md")"
SEC=""; verified_as "$ONE" "2 / 2" "$OTHER_SHA" "${ROW[@]}"; chain_after "a report of another commit" "$HALTED" implemented "#6 "
rm "$FIX/6.html"; BEFORE=$OTHER_SHA; chain_after "no report, and the run made a commit" "$HALTED" implemented "#6 "
BEFORE=""; chain_after "… or it is not known where it began" "$HALTED" diagnosed "#6 "
unset BEFORE; chain_after "stopped before any commit" "$HALTED" diagnosed ""
mv "$FIX/6" "$W/6"; chain_after "… and GitHub does not answer" "$HALTED" diagnosed "#6 "; mv "$W/6" "$FIX/6"
verified_as "$ONE" "2 / 2" "$HEAD_SHA" "${ROW[@]}"; chain_after "no commit, and a verify report that is not clean" "$HALTED" diagnosed "#6 "
commit "fix: w (#6)"; HEAD_SHA=$(git -C "$R" rev-parse HEAD); rm "$FIX/6.html"
chain_after "no new commit, and the branch has one of the issue" "$HALTED" implemented "#6 "
free; assert_eq "a meeting that made no report" "processed=meeting queue=6 12 chained= meetings=5 went-on=1 " "$(dispatch bash 5 diagnosed) $(held)"
OUTCOME_ROOT="$W/none"; chain_after "the script does not run" "$HALTED" verified "#6 "; unset OUTCOME_ROOT SEC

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
assert_grep "the chain asks for that answer right before" "  SECURITY_LEFT=''" "$(grep -B1 '# >>> phase-dispatch' "$PLUGIN/skills/idd-all-chain/SKILL.md")"
verified_as "$ONE" "1 / 2" "$HEAD_SHA" "${ROW[@]}"; chain_after "… not with a requirement that is not met" "$HALTED"
verified_as "1 blocking, 1 in-scope fix, 0 follow-up" "2 / 2" "$HEAD_SHA" "${ROW[@]}" HIGH b Blocking
chain_after "one Blocking row: the root is halted" "$HALTED"
verified_as "$ONE, 1 needs decision" "2 / 2" "$HEAD_SHA" "${ROW[@]}" MEDIUM b "Needs decision"
chain_after "a row waits for a maintainer: the root is halted" "$HALTED"
verified_as "0 blocking, 2 in-scope fix, 0 follow-up" "2 / 2" "$HEAD_SHA" "${ROW[@]}"
chain_after "the gate cannot read the report: the root is halted" "$HALTED"
rm "$FIX/6.html"
chain_after "no verify report: the root is halted" "$HALTED"; free; rm "$FIX/phase"

echo "run-route: the pull request and the final report of a chain with an issue left open, as written (#891)"
python3 - "$PLUGIN/skills/idd-all-chain/SKILL.md" "$W" <<'PY'
import re, sys
blocks = re.findall(r'^```bash\n(.*?)\n```', open(sys.argv[1], encoding='utf-8').read(), re.S | re.M)
for name, mark in (("pr.sh", "OVERVIEW_ROWS="), ("report.sh", "FOREST_OUTPUT=")):
    open(f"{sys.argv[2]}/{name}", "w", encoding="utf-8").write(next(b for b in blocks if mark in b).replace("'<SCRUB>'", "'light'"))
PY
# a plugin folder whose gh-egress.sh keeps what it was given, and an origin that takes the push
P="$W/plugin"; mkdir -p "$P/scripts"; ln -s "$PLUGIN/scripts/block-values.py" "$PLUGIN/scripts/issue-ref.py" "$PLUGIN/scripts/lib" "$P/scripts/"
printf '%s\n' 'printf "%s\n" "$@" > "$EGRESS_SEEN"; echo https://github.com/o/r/pull/9' > "$P/scripts/gh-egress.sh"
git_fixture_init "$W/o.git" --bare; git -C "$R" remote add origin "$W/o.git"
printf '{"spawned": [{"issue_number": 6, "spawned_by": "idd-verify", "spawn_step": "Step 5b", "spawn_kind": "sister-bug", "root_id": 5}]}' > "$W/m.json"
ended() { # shell block "how #6 ended" → what the block printed; #5 is the root and is verified
  local f=(); [ "$1" = bash ] || f=(-f)
  EGRESS_SEEN="$W/pr.txt" CLAUDE_PLUGIN_ROOT="$P" CWD="$R" GITHUB_REPO=o/r DEFAULT=main CLUSTER_BRANCH=idd/chain-5-x MANIFEST="$W/m.json" \
    REVIEW_FLAG="" LOWEST_ROOT=5 N_ROOTS=1 TRAVERSAL=dfs "$1" ${f[@]+"${f[@]}"} -c '
    declare -A PROCESSED FAIL_ROOTS ROOT_ID_MAP DEPTH_MAP 2>/dev/null
    ROOT_ISSUES_SORTED=(5); CHAINED_ORDER=(5 6); FAILED_AT=(); MEETINGS=(); ROOT_ID_MAP[5]=5; ROOT_ID_MAP[6]=5; DEPTH_MAP[5]=0; DEPTH_MAP[6]=1
    PROCESSED[5]=verified; PROCESSED[6]=$2; PR_URL=${3:-https://github.com/o/r/pull/9}; REFS_LIST="#5 #6"
    eval "$(cat "$1")"' _ "$W/$2" "$3" "${4:-}" 2>&1; }
LEFT="open: row 4 (MEDIUM): the message names no file — https://github.com/o/r/issues/6#issuecomment-77"
for sh in bash zsh; do
  OUT=$(ended "$sh" report.sh "$LEFT")
  assert_grep "$sh: the report names the open row and its verify report" "△ #6: row 4 (MEDIUM): the message names no file — https://github.com/o/r/issues/6#issuecomment-77" "$OUT"
  assert_grep "$sh: … its root is OPEN, not PASS" "#5: OPEN (went on; In-scope fixes left at #6; 1 spawn processed)" "$OUT"
  refute_grep "$sh: … and nothing says the cluster passed" "PASS across cluster" "$OUT"
  assert_grep "$sh: … the tree marks the issue" "△ #6 (depth 1" "$OUT"
  OUT=$(ended "$sh" report.sh verified)
  assert_grep "$sh: nothing left open: PASS, as before" "#5: PASS (1 spawn processed)" "$OUT"
  assert_grep "$sh: … and the cluster is ready" "verify-gated PASS across cluster — cluster ready to merge" "$OUT"
  ended "$sh" pr.sh "$LEFT" > /dev/null; PR=$(cat "$W/pr.txt" 2>/dev/null); rm -f "$W/pr.txt"
  assert_grep "$sh: the pull request says which issue is left open" "- [ ] **In-scope fixes left open** at #6" "$PR"
  assert_grep "$sh: … in the overview too" "| #6 | 5 | idd-verify Step 5b | needs-fix |" "$PR"
  refute_grep "$sh: … and not that every verify passed" "per-issue verify PASS" "$PR"
  ended "$sh" pr.sh verified > /dev/null; PR=$(cat "$W/pr.txt" 2>/dev/null); rm -f "$W/pr.txt"
  assert_grep "$sh: nothing left open: the box is ticked, as before" "- [x] **Verify-gated**: per-issue verify PASS" "$PR"
  git -C "$W/o.git" update-ref -d refs/heads/idd/chain-5-x; git -C "$R" config --local "$KEY" "#6"
  OUT=$(ended "$sh" pr.sh verified); assert_grep "$sh: a security vulnerability is open: no pull request" "No cluster PR: a security vulnerability is open, or not ruled out, at #6" "$OUT"
  assert_eq "$sh: … and nothing was pushed" "none " "$([ -e "$W/pr.txt" ] && echo some || echo none) $(git -C "$W/o.git" for-each-ref)"
  OUT=$(ended "$sh" report.sh verified withheld); assert_grep "$sh: … the report says where the commits are" "a security vulnerability is open, or not ruled out, at #6 — the branch is only in this clone" "$OUT"
  refute_grep "$sh: … and does not say that the cluster is ready" "ready to merge" "$OUT"; git -C "$R" config --local --unset-all "$KEY"
done

echo "run-route: the final report of several roots, as written"
# spectra-scenario: idd-all-chain / multi-root forest report shows per-root status / forest tree output for the scenario above
printf '{"spawned": [%s, %s, %s]}' '{"issue_number": 34, "spawned_by": "idd-implement", "spawn_step": "Step 5.7", "spawn_kind": "sister-bug", "root_id": 44}' \
  '{"issue_number": 41, "spawned_by": "idd-verify", "spawn_step": "Phase 4", "spawn_kind": "follow-up-finding", "root_id": 44}' \
  '{"issue_number": 48, "spawned_by": "idd-plan", "spawn_step": "Step 2.5", "spawn_kind": "tangential", "root_id": 45}' > "$W/m4.json"
WANT="$(awk '/^##### Example: forest tree output for the scenario above/{on=1} on && /^```$/{k++; next} k==1{print} k==2{exit}' "$PLUGIN/../../openspec/specs/idd-all-chain/spec.md")"
assert_true "the Example was found" '[ "$(printf "%s\n" "$WANT" | wc -l)" -ge 12 ]'
for sh in bash zsh; do f=(); [ "$sh" = bash ] || f=(-f)
  OUT=$(CLAUDE_PLUGIN_ROOT="$P" CWD="$R" DEFAULT=main CLUSTER_BRANCH=idd/chain-5-x MANIFEST="$W/m4.json" REVIEW_FLAG="" TRAVERSAL=dfs "$sh" ${f[@]+"${f[@]}"} -c '
    declare -A PROCESSED FAIL_ROOTS ROOT_ID_MAP DEPTH_MAP 2>/dev/null
    ROOT_ISSUES_SORTED=(44 45 46 50); CHAINED_ORDER=(44 34 41 45 46); FAILED_AT=(48); MEETINGS=()
    for i in 44 34 41; do ROOT_ID_MAP[$i]=44; done; for i in 45 48; do ROOT_ID_MAP[$i]=45; done; ROOT_ID_MAP[46]=46; ROOT_ID_MAP[50]=50
    for i in 44 45 46 50; do DEPTH_MAP[$i]=0; done; DEPTH_MAP[34]=1; DEPTH_MAP[41]=2; DEPTH_MAP[48]=1
    for i in 44 34 41 45; do PROCESSED[$i]=verified; done; PROCESSED[48]=failed; FAIL_ROOTS[45]=1
    PROCESSED[46]="open: row 4 (LOW): a comma — https://github.com/o/r/issues/46#issuecomment-9"
    PR_URL=https://github.com/o/r/pull/9; REFS_LIST="#44 #45 #46 #34 #41"; eval "$(cat "$1")"' _ "$W/report.sh" 2>&1)
  assert_eq "$sh: the tree and the summary are those of the Example" "$(grep -v '^$' <<<"$WANT")" "$(sed -n '/^Forest summary/,/^  #50:/p' <<<"$OUT" | grep -v '^$')"
done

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
