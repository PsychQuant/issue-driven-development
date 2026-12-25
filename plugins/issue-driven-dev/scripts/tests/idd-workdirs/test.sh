#!/usr/bin/env bash
# idd-workdirs — scripts/idd-workdirs.py list (#850): every linked worktree of a repository, whatever its name and
# wherever it is, and the standalone clones under .claude/worktrees, one line each. `idd-worktree.sh list` names
# only `.claude/worktrees/idd-<N>`; in one repository it showed 1 of 57.
#
# Self-contained: throwaway repositories, a bare repository as origin, a fake gh, no network.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SCRIPT="$PLUGIN/scripts/idd-workdirs.py"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
trap 'git_fixture_cleanup' EXIT
WORK=$(git_fixture_mktemp) || exit 1

echo "idd-workdirs: every working folder of a repository"

STUB="$WORK/bin"; mkdir -p "$STUB"
# A gh that answers only `gh pr list …`, from $PR_JSON; $GH_FAIL=1 makes it fail. Each call is logged.
cat > "$STUB/gh" <<'GH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
[ "${GH_FAIL:-}" = 1 ] && { echo "gh: HTTP 403" >&2; exit 1; }
[ "$1 $2" = "pr list" ] && { cat "$PR_JSON"; exit 0; }
echo "unexpected gh $*" >&2; exit 1
GH
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$STUB/gh"
export GH_LOG="$WORK/gh.log" PR_JSON="$WORK/prs.json"; : > "$GH_LOG"; echo '[]' > "$PR_JSON"

O="$WORK/origin.git"; M="$WORK/main"
git_fixture_init "$O" --bare -b main
git_fixture_init "$M" -b main
git -C "$M" config user.email dev@example.test; git -C "$M" config user.name "Dev Example"
git -C "$M" remote add origin "$O"
echo seed > "$M/seed.txt"; echo 'build/' > "$M/.gitignore"; git -C "$M" add seed.txt .gitignore; git -C "$M" commit -qm seed
git -C "$M" push -q origin main
M="$(git -C "$M" rev-parse --show-toplevel)"
run() { OUT="$(env PATH="$STUB:$PATH" python3 "$SCRIPT" "$@" 2>"$WORK/err")"; RC=$?; ERR="$(cat "$WORK/err")"; }
row() { printf '%s\n' "$OUT" | awk -F'\t' -v p="$1" '$2 == p'; }
col() { row "$1" | cut -f"$2"; }

run list --repo-root "$M"
assert_exit "a repository with nothing but its main folder: exit 0" 0 "$RC"
assert_eq "…and nothing is printed" "" "$OUT"
assert_eq "…and gh is not asked" 0 "$(wc -l < "$GH_LOG" | tr -d ' ')"

# linked worktrees: the helper's own name, other names, another place, a detached HEAD with a commit of its own
OUTSIDE="$(git_fixture_mktemp)" || exit 1
git -C "$M" worktree add -q -b idd/12-x "$M/.claude/worktrees/idd-12" main
git -C "$M" worktree add -q -b chain/lane1 "$M/.claude/worktrees/chain-lane1" main
git -C "$M" worktree add -q -b feature/outside "$OUTSIDE/elsewhere" main
git -C "$M" worktree add -q --detach "$OUTSIDE/detached" main
git -C "$M" worktree add -q --detach "$OUTSIDE/detached-clean" main
git -C "$M" worktree add -q -b gone/soon "$OUTSIDE/vanished" main
W1="$M/.claude/worktrees/idd-12"; W2="$M/.claude/worktrees/chain-lane1"; W3="$OUTSIDE/elsewhere"; W4="$OUTSIDE/detached"
W5="$OUTSIDE/detached-clean"; W6="$OUTSIDE/vanished"
echo wip > "$W2/new.txt"; echo wip2 > "$W2/new2.txt"; echo more >> "$W2/seed.txt"
mkdir -p "$W2/build"; echo o > "$W2/build/out.o"
echo lost > "$W4/lost.txt"; git -C "$W4" add lost.txt; git -C "$W4" commit -qm "on no branch"
rm -rf "$W6"
# standalone clones: one of idd-clone.py, one as rest mode makes them, one under another name; a plain folder is none
C1="$(python3 "$PLUGIN/scripts/idd-clone.py" create 7 --repo-root "$M" 2>/dev/null | tail -1)"
git clone -q "$O" "$M/.claude/worktrees/rest-9"; git clone -q "$O" "$M/.claude/worktrees/scratch"
mkdir -p "$M/.claude/worktrees/just-a-folder"
C2="$M/.claude/worktrees/rest-9"; C3="$M/.claude/worktrees/scratch"
echo c >> "$C2/seed.txt"; git -C "$C2" -c user.email=dev@example.test -c user.name=Dev commit -qam "not pushed"
echo s >> "$C1/seed.txt"; git -C "$C1" stash -q

# spec-example: idd-worktree-isolation / what the list of working folders says
cat > "$PR_JSON" <<'JSON'
[{"number": 40, "state": "MERGED", "headRefName": "idd/12-x", "isCrossRepository": false},
 {"number": 41, "state": "OPEN", "headRefName": "chain/lane1", "isCrossRepository": false},
 {"number": 39, "state": "CLOSED", "headRefName": "chain/lane1", "isCrossRepository": false},
 {"number": 50, "state": "OPEN", "headRefName": "feature/outside", "isCrossRepository": true}]
JSON
run list --repo-root "$M"
assert_exit "list: exit 0" 0 "$RC"
assert_eq "list: one line for each linked worktree and each standalone clone" 9 "$(printf '%s\n' "$OUT" | grep -c .)"
assert_eq "list: gh was asked once for all of them" 1 "$(wc -l < "$GH_LOG" | tr -d ' ')"
for w in "$W1" "$W2" "$W3" "$W4" "$W5" "$W6"; do assert_eq "list: $(basename "$w") is a worktree" worktree "$(col "$w" 1)"; done
assert_eq "list: the main folder is not listed" "" "$(row "$M")"
assert_eq "list: a plain folder under .claude/worktrees is not listed" "" "$(row "$M/.claude/worktrees/just-a-folder")"
assert_eq "list: the branch" "idd/12-x" "$(col "$W1" 3)"
assert_eq "list: a merged pull request" "pr=#40 merged" "$(col "$W1" 4)"
assert_eq "list: an open pull request is shown before a closed one of the same branch" "pr=#41 open (+1 more)" "$(col "$W2" 4)"
assert_eq "list: a pull request from a fork with the same branch name is not this branch's" "pr=none" "$(col "$W3" 4)"
assert_eq "list: a clean worktree" "changes=0+0" "$(col "$W1" 5)"
assert_eq "list: one changed file and two untracked files; an ignored file is neither" "changes=1+2" "$(col "$W2" 5)"
assert_eq "list: no commit without a name on a branch" "loose=0" "$(col "$W1" 6)"
assert_grep "list: a detached HEAD says so in its branch column" "(detached HEAD " "$(col "$W4" 3)"
assert_eq "list: a detached HEAD has no pull request to look for" "pr=-" "$(col "$W4" 4)"
assert_eq "list: its commit that no branch or tag reaches is counted" "loose=1" "$(col "$W4" 6)"
assert_grep "list: …and flagged" "DETACHED" "$(col "$W4" 8)"
assert_grep "list: …with what removing the folder would do" "1 commit(s) on no branch or tag" "$(col "$W4" 8)"
assert_eq "list: a detached HEAD on a commit a branch has counts none" "loose=0" "$(col "$W5" 6)"
assert_grep "list: …and is still flagged as detached" "DETACHED" "$(col "$W5" 8)"
assert_eq "list: a worktree whose folder is gone keeps the branch git recorded" "gone/soon" "$(col "$W6" 3)"
assert_eq "list: …its numbers are unknown, not 0" "changes=?+?" "$(col "$W6" 5)"
assert_grep "list: …and it says the folder is missing" "folder-missing" "$(col "$W6" 8)"
assert_eq "list: the clone of idd-clone.py" clone "$(col "$C1" 1)"
assert_eq "list: the directory of rest mode" rest "$(col "$C2" 1)"
assert_eq "list: a clone under another name" other-clone "$(col "$C3" 1)"
assert_eq "list: a clone counts the commits no remote-tracking ref reaches" "unpushed=1" "$(col "$C2" 6)"
assert_eq "list: …and none when there is none" "unpushed=0" "$(col "$C3" 6)"
assert_grep "list: the stash of a clone is noted" "stashes=1" "$(col "$C1" 8)"
assert_eq "list: a number that could not be read is never shown as 0" "" "$(printf '%s\n' "$OUT" | awk -F'\t' '$8 ~ /folder-missing|unreadable/ && ($5 ~ /=0/ || $6 ~ /=0/ || $7 ~ /=0/)')"

# #880: a clone that `create --dir` put elsewhere is listed too, once
AWAY="$(python3 "$PLUGIN/scripts/idd-clone.py" create 21 --repo-root "$M" --dir "$OUTSIDE/clone at 21" 2>/dev/null | tail -1)"
NEAR="$(python3 "$PLUGIN/scripts/idd-clone.py" create 22 --repo-root "$M" --dir "$M/.claude/worktrees/named" 2>/dev/null | tail -1)"
run list --repo-root "$M"
assert_eq "list: a clone at a given place outside" "clone" "$(col "$AWAY" 1)"
assert_eq "list: a clone at a given place below .claude/worktrees is one line, of its kind" "clone 11" "$(col "$NEAR" 1) $(printf '%s\n' "$OUT" | grep -c .)"
mv "$M/.git/idd-clone-places" "$M/places"; printf '[broken' > "$M/.git/idd-clone-places"; run list --repo-root "$M"
assert_exit "list: the record of the places cannot be read: exit 0" 0 "$RC"; assert_grep "list: …with a note" "note: the places given to idd-clone.py create --dir could not be read" "$ERR"
mv "$M/places" "$M/.git/idd-clone-places"; rm -rf "$AWAY" "$NEAR"

# it only reads
BEFORE="$(git -C "$M" for-each-ref | cksum; git -C "$M" worktree list --porcelain | cksum; ls -A "$M/.claude/worktrees" "$OUTSIDE" | cksum)"
run list --repo-root "$M"
assert_eq "list removes nothing and changes no ref" "$BEFORE" "$(git -C "$M" for-each-ref | cksum; git -C "$M" worktree list --porcelain | cksum; ls -A "$M/.claude/worktrees" "$OUTSIDE" | cksum)"
assert_true "list leaves the detached commit where it was" "git -C '$W4' cat-file -e HEAD"

# spec-example: idd-worktree-isolation / commits only a worktree's own records reach
for w in "$W1" "$W3" "$W4" "$W5"; do assert_eq "own-log: none in $(basename "$w")" "own-log=0" "$(col "$w" 7)"; done
assert_eq "own-log: unknown for a folder that is gone, not 0" "own-log=?" "$(col "$W6" 7)"
assert_eq "own-log: not asked of a clone" "own-log=-" "$(col "$C1" 7)"
echo l > "$W5/l.txt"; git -C "$W5" add l.txt; git -C "$W5" commit -qm "left in the reflog"; ORPHAN="$(git -C "$W5" rev-parse HEAD)"; git -C "$W5" reset -q --hard HEAD~1
echo k > "$W3/k.txt"; git -C "$W3" add k.txt; git -C "$W3" commit -qm "before the amend"; git -C "$W3" commit -q --amend -m "after it"
run list --repo-root "$M" --no-pr
assert_eq "own-log: a commit reset away on a detached HEAD: loose stays 0" "loose=0" "$(col "$W5" 6)"
assert_eq "own-log: …and own-log counts it" "own-log=1" "$(col "$W5" 7)"
assert_grep "own-log: …the note says removing the worktree deletes the reflog" "only this worktree's own reflog reaches" "$(col "$W5" 8)"
assert_eq "own-log: an amended commit is in the reflog of its branch too, which stays: not counted" "own-log=0" "$(col "$W3" 7)"
# an entry that expired leaves its commit in the old column of the next one: git keeps the commit by that column
LOGF="$(git -C "$W5" rev-parse --absolute-git-dir)/logs/HEAD"; grep -v "^[0-9a-f]* $ORPHAN " "$LOGF" > "$WORK/log"; cat "$WORK/log" > "$LOGF"
rm -f "$(dirname "$(dirname "$LOGF")")/ORIG_HEAD"   # the reset above left the commit there as well
assert_true "own-log: the fixture has the commit in the old column only" "grep -q '^$ORPHAN ' '$LOGF' && ! grep -q '^[0-9a-f]* $ORPHAN ' '$LOGF'"
run list --repo-root "$M" --no-pr
assert_eq "own-log: a commit only the old column of the reflog names is counted" "own-log=1" "$(col "$W5" 7)"
BLOG="$M/.git/logs/refs/heads/feature/outside"; OLD="$(git -C "$W3" rev-parse 'HEAD@{1}')"; grep -v "^[0-9a-f]* $OLD " "$BLOG" > "$WORK/log"; cat "$WORK/log" > "$BLOG"
run list --repo-root "$M" --no-pr
assert_eq "own-log: …and one the old column of a shared reflog names stays: not counted" "own-log=0" "$(col "$W3" 7)"
git -C "$M" worktree remove --force "$W5"
assert_grep "own-log: what the count means: after the removal nothing reaches that commit" "$ORPHAN" "$(git -C "$M" fsck --unreachable --no-dangling 2>/dev/null)"
git -C "$M" worktree add -q --detach "$W5" main

# spec-example: idd-worktree-isolation / the working folders of a submodule checkout
TOP="$WORK/top"; git_fixture_init "$TOP" -b main
git -C "$TOP" -c protocol.file.allow=always submodule add -q "$O" sub > /dev/null 2>&1; SUB="$(git -C "$TOP/sub" rev-parse --show-toplevel)"
git -C "$SUB" worktree add -q --detach "$SUB/.claude/worktrees/lane" main; git clone -q "$O" "$SUB/.claude/worktrees/rest-3"
run list --repo-root "$SUB" --no-pr
assert_eq "a submodule checkout: its worktree and its clone are listed" "rest worktree" "$(printf '%s\n' "$OUT" | cut -f1 | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"

# from a linked worktree and from a clone the answer is about the same repository
run list --repo-root "$W3"
assert_eq "list from a linked worktree lists the same folders" 9 "$(printf '%s\n' "$OUT" | grep -c .)"

# a clone of another repository on a branch named as one of this repository's pull requests: the pull request is not its
# own (review of PR #860), so the pr column says unknown; a clone of this repository keeps its answer
O2="$WORK/other-origin.git"; git_fixture_init "$O2" --bare -b main
git clone -q "$O" "$M/.claude/worktrees/foreign"; git -C "$M/.claude/worktrees/foreign" remote set-url origin "$O2"
git -C "$M/.claude/worktrees/foreign" checkout -q -b idd/12-x
git -C "$C3" checkout -q -b idd/12-x
run list --repo-root "$M"
assert_eq "list: a clone whose origin is another repository does not take this repository's pull request" "pr=unknown" "$(col "$M/.claude/worktrees/foreign" 4)"
assert_eq "list: a clone of this repository on the same branch does" "pr=#40 merged" "$(col "$C3" 4)"
git -C "$C3" checkout -q main; git -C "$C3" branch -q -D idd/12-x; rm -rf "$M/.claude/worktrees/foreign"

# spec-example: idd-worktree-isolation / when the pull requests cannot be read
: > "$GH_LOG"; OUT="$(env PATH="$STUB:$PATH" GH_FAIL=1 python3 "$SCRIPT" list --repo-root "$M" 2>"$WORK/err")"; RC=$?; ERR="$(cat "$WORK/err")"
assert_exit "gh fails: exit 0" 0 "$RC"
assert_eq "gh fails: every folder on a branch says unknown, never none" "" "$(printf '%s\n' "$OUT" | cut -f4 | grep -v -e '^pr=unknown$' -e '^pr=-$')"
assert_grep "gh fails: a note says why" "note: pull requests could not be read" "$ERR"
: > "$GH_LOG"; run list --repo-root "$M" --no-pr
assert_eq "--no-pr: gh is not asked" 0 "$(wc -l < "$GH_LOG" | tr -d ' ')"
assert_eq "--no-pr: the column says unknown" "pr=unknown" "$(col "$W1" 4)"
python3 - "$PR_JSON" <<'PY'
import json, sys
json.dump([{"number": i + 1, "state": "CLOSED", "headRefName": f"old/{i}", "isCrossRepository": False} for i in range(1000)],
          open(sys.argv[1], "w"))
PY
run list --repo-root "$M"
assert_eq "a list that may have been cut: a branch that is not in it says unknown" "pr=unknown" "$(col "$W1" 4)"
assert_grep "…and a note says the list stopped" "stopped at 1000 entries" "$ERR"
echo 'not json' > "$PR_JSON"; run list --repo-root "$M"
assert_eq "gh prints something that is not JSON: unknown" "pr=unknown" "$(col "$W1" 4)"
echo '[]' > "$PR_JSON"; : > "$GH_LOG"; run list --repo-root "$M" --gh-repo owner/name
assert_grep "--gh-repo is handed to gh" "--repo owner/name" "$(cat "$GH_LOG")"
assert_eq "an empty list that was not cut: none" "pr=none" "$(col "$W1" 4)"

run list --repo-root "$M" --json
assert_eq "--json prints the same folders as a list" 9 "$(printf '%s' "$OUT" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))')"
assert_eq "--json carries the fields as values" "True 1" "$(printf '%s' "$OUT" | python3 -c 'import json,sys
rows = {r["path"]: r for r in json.load(sys.stdin)}
print(rows[sys.argv[1]]["detached"], rows[sys.argv[1]]["loose"])' "$W4")"

# usage
run; assert_exit "no subcommand: exit 2" 2 "$RC"
run list; assert_exit "list without --repo-root: exit 2" 2 "$RC"
run list --repo-root "$M" --remove; assert_exit "there is no option that removes: exit 2" 2 "$RC"
run remove --repo-root "$M"; assert_exit "there is no subcommand that removes: exit 2" 2 "$RC"
NOREPO="$(git_fixture_mktemp)" || exit 1; run list --repo-root "$NOREPO"; assert_exit "outside a repository: exit 3" 3 "$RC"

# the texts that send people here
REF="$PLUGIN/references/worktree-isolation.md"; CHAIN="$PLUGIN/skills/idd-all-chain/SKILL.md"
assert_output_grep "the reference names the command" 'scripts/idd-workdirs.py" list --repo-root' "$REF"
assert_output_grep "…and says it removes nothing" "只列出，不刪" "$REF"
assert_output_grep "…and that removing a worktree deletes its own reflog (#863)" "logs/HEAD" "$REF"
refute_output_grep "…not that the reflog still has the commits afterwards" "就只剩 reflog 找得到" "$REF"
# spec-example: idd-all-chain / where the cluster branch is isolated
STEP05="$(awk '/^#### Step 0\.5: /{f=1; next} f && /^#{2,4} /{f=0} f' "$CHAIN")"
assert_grep "idd-all-chain Step 0.5 makes the clone with idd-clone.py" 'scripts/idd-clone.py" create <lowest root> --repo-root "$CWD"' "$STEP05"
assert_grep "…says the chain is started again in it" "--cwd <the folder it prints>" "$STEP05"
assert_grep "…names the place" ".claude/worktrees/clone-<lowest root>/" "$STEP05"
assert_grep "…and who removes it" '`idd-close` of' "$STEP05"
assert_grep "…from where" 'run from the main folder' "$STEP05"
assert_grep "…and still refuses to clear a shared tree" "NEVER manually" "$STEP05"
refute_grep "idd-all-chain no longer prefers a git worktree add without a place" 'Prefer an isolated `git worktree add`' "$(cat "$CHAIN")"
SEC="$(awk '/^## Cluster branch/{f=1; next} f && /^## /{f=0} f' "$REF")"
assert_grep "the reference says where the clone of a chain is" 'clone-<最小的 root 號>/' "$SEC"
assert_grep "…that idd-close of that root removes it" 'idd-clone.py cleanup' "$SEC"
assert_grep "…when it runs from the main folder" '從主資料夾執行' "$SEC"
assert_grep "…and that a hand-made worktree is only listed" 'git worktree add' "$SEC"

print_summary "idd-workdirs"
