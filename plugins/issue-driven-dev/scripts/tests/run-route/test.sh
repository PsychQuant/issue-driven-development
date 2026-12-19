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
case "$2" in
  repos/o/r) echo main ;;
  repos/o/r/issues/*/comments) n="${2%/comments}"; n="${n##*/}"; [ -f "$FIX/$n" ] || exit 1
    jq -Rs '[{body: ., author_association: "OWNER", login: "o"}]' < "$FIX/$n" ;;
  repos/o/r/issues/*) printf '## Current Status\n\n**Phase**: diagnosed\n' ;;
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
assert_eq "GitHub does not answer" unknown "$(route 10)"
assert_eq "no repository" unknown "$(bash "$PLUGIN/scripts/run-route.sh" --cwd "$W/none" --repo o/r --issue 5 --base main)"
assert_eq "without --base: origin's default branch" code "$(bash "$PLUGIN/scripts/run-route.sh" --cwd "$R" --repo o/r --issue 7)"

echo "run-route: the dispatch of the chain, as written"
awk '/# <<< phase-dispatch/{exit} on{print} /# >>> phase-dispatch/{on=1}' "$PLUGIN/skills/idd-all-chain/SKILL.md" > "$W/dispatch.sh"
assert_true "the dispatch was found" "[ \$(wc -l < '$W/dispatch.sh') -ge 20 ]"
# #5 and #6 are issues of root 5, #12 of root 12; CURRENT has ended with PHASE
dispatch() { # shell current phase
  local f=(); [ "$1" = bash ] || f=(-f)
  CLAUDE_PLUGIN_ROOT="$PLUGIN" CWD="$R" GITHUB_REPO=o/r DEFAULT=main CURRENT="$2" PHASE="$3" "$1" ${f[@]+"${f[@]}"} -c '
    declare -A PROCESSED FAIL_ROOTS ROOT_ID_MAP 2>/dev/null   # bash 3.2 has no such maps: the numbers then index plain arrays
    FAILED_ROOTS=""; CHAINED_ORDER=(); FAILED_AT=(); MEETINGS=(); CURRENT_ROOT=5
    ROOT_ID_MAP[5]=5; ROOT_ID_MAP[6]=5; ROOT_ID_MAP[12]=12; QUEUE=(6 12)
    F=$1; G=0
    for once in 1; do eval "$(cat "$F")"; G=1; done   # eval, not the dot command: zsh keeps a continue inside a sourced file
    echo "processed=${PROCESSED[$CURRENT]} queue=${QUEUE[*]} chained=${CHAINED_ORDER[*]} meetings=${MEETINGS[*]} went-on=$G" ' _ "$W/dispatch.sh" 2>&1 | tail -1
}
for sh in bash zsh; do
  assert_eq "$sh: a meeting fails nothing: its root's queue stays, and its spawns are read" "processed=meeting queue=6 12 chained= meetings=5 went-on=1" "$(dispatch "$sh" 5 diagnosed)"
  assert_eq "$sh: … also when the phase of its body was not synced" "processed=meeting queue=6 12 chained= meetings=5 went-on=1" "$(dispatch "$sh" 5 '')"
  assert_eq "$sh: a bug that stopped at diagnosed is a failure, as before" "processed=failed queue=12 chained= meetings= went-on=0" "$(dispatch "$sh" 6 diagnosed)"
  assert_eq "$sh: needs-fix is a failure, whatever its Diagnosis says now" "processed=failed queue=12 chained= meetings= went-on=0" "$(dispatch "$sh" 7 needs-fix)"
  assert_eq "$sh: GitHub does not answer: a failure, not a meeting" "processed=failed queue=12 chained= meetings= went-on=0" "$(dispatch "$sh" 10 diagnosed)"
  assert_eq "$sh: verified" "processed=verified queue=6 12 chained=6 meetings= went-on=1" "$(dispatch "$sh" 6 verified)"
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
