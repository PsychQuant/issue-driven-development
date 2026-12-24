#!/usr/bin/env bash
# take-branch — the name of the branch of an issue is taken (#391). Real git with a local bare origin, a stand-in gh.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
W=$(git_fixture_mktemp) || exit 1
unset CLAUDE_CODE_REMOTE
mkdir "$W/bin"
cat > "$W/bin/gh" <<'GH'
#!/usr/bin/env python3
# the title, the default branch, and the merged pull requests of the scenario ($GHD/merged: one head commit a line)
import json, os, subprocess, sys
a, d = sys.argv[1:], os.environ["GHD"]
path = next((x for x in a if x.startswith("repos/")), "")
if "/pulls" in path:
    f = os.path.join(d, "merged")
    if os.path.exists(os.path.join(d, "down")):
        sys.exit(1)
    heads = open(f).read().split() if os.path.exists(f) else []
    out = [{"number": i + 1, "body": "", "merged_at": "2026-01-02T00:00:00Z", "created_at": "2026-01-01T00:00:00Z", "state": "closed",
            "html_url": "u", "head": {"ref": "x", "sha": h}, "base": {"ref": "main"}} for i, h in enumerate(heads)]
elif "/issues/" in path:
    out = {"title": open(os.path.join(d, "title"), encoding="utf-8").read() if os.path.exists(os.path.join(d, "title")) else "Weekly sync"}
else:
    out = {"default_branch": "main"}
text = json.dumps(out)
if "--jq" in a:
    text = subprocess.run(["jq", "-r", "-c", a[a.index("--jq") + 1]], input=text, capture_output=True, text=True).stdout
sys.stdout.write(text)
GH
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/bin/gh"
export PATH="$W/bin:$PATH"
B=idd/19-weekly-sync
SEQ=0
new() { # → R (a clone on main), O; origin's main then gets one more commit, so a branch made earlier is behind
  SEQ=$((SEQ + 1)); O="$W/o$SEQ.git"; R="$W/r$SEQ"; export GHD="$W/g$SEQ"; mkdir "$GHD"
  git_fixture_init "$O" --bare -b main; git_fixture_init "$R" -b main
  git -C "$R" config user.email d@example.test; git -C "$R" config user.name D; git -C "$R" remote add origin "$O"
  echo a > "$R/a"; git -C "$R" add a; git -C "$R" commit -qm a; git -C "$R" push -q origin main
  OLD=$(git -C "$R" rev-parse HEAD)
}
ahead() { echo b > "$R/b"; git -C "$R" add b; git -C "$R" commit -qm b; git -C "$R" push -q origin main; MAIN=$(git -C "$R" rev-parse HEAD); }
work() { git -C "$R" checkout -q -b "${1:-$B}" "$OLD"; echo w > "$R/w"; git -C "$R" add w; git -C "$R" commit -qm "w (#19)"; WORKED=$(git -C "$R" rev-parse HEAD); git -C "$R" checkout -q main; }
take() { OUT=$(bash "$PLUGIN/scripts/take-branch.sh" --cwd "$R" --repo o/r --branch "$B" --default main 2> "$W/err"); RC=$?; ERR=$(cat "$W/err"); }
row() { assert_eq "$1" "$2|$3|$4" "$RC|$OUT|$(git -C "$R" branch --show-current):$(git -C "$R" rev-parse HEAD)"; }

# spec-example: idd-pr-hitl-modes / the branch name of an issue is taken
new; git -C "$R" branch "$B"; ahead; take;      row "an empty branch is used again, from the newest default branch" 0 "$B" "$B:$MAIN"
new; work; ahead; take;                          row "a branch with commits: the run goes on with it" 0 "$B" "$B:$WORKED"
new; work; ahead; echo "$WORKED" > "$GHD/merged"; take; row "the leftover of a merged pull request: a new branch" 0 "$B-2" "$B-2:$MAIN"
assert_eq "… and the leftover keeps its commit" "$WORKED" "$(git -C "$R" rev-parse "$B")"
git -C "$R" checkout -q main; take;              row "… and the next number when that is taken too" 0 "$B-3" "$B-3:$MAIN"
new; work; ahead; git -C "$R" push -q origin "$B"; git -C "$R" branch -q -D "$B"; echo "$WORKED" > "$GHD/merged"; take
row "a merged leftover that is only on origin: a new branch (a push to that name would be refused)" 0 "$B-2" "$B-2:$MAIN"
new; work; ahead; git -C "$R" push -q origin "$B"; git -C "$R" branch -q -D "$B"; take
row "only on origin, with a commit of the issue that never landed: the run goes on with it" 0 "$B" "$B:$WORKED"
new; work; ahead; git -C "$R" push -q origin "$B"; git -C "$R" branch -q -D "$B"; touch "$GHD/down"; take
row "only on origin, and GitHub does not answer: a new branch" 0 "$B-2" "$B-2:$MAIN"
assert_grep "… and one line says so" "it cannot be told that it holds unmerged work" "$ERR"
new; git -C "$R" checkout -q -b "$B" "$OLD"; git -C "$R" commit -q --allow-empty -m "other work (#190)"; git -C "$R" push -q origin "$B"; git -C "$R" checkout -q main; git -C "$R" branch -q -D "$B"; ahead; take
row "only on origin, with commits of another issue: a new branch" 0 "$B-2" "$B-2:$MAIN"
new; work; ahead; git -C "$R" push -q origin "$B"; git -C "$R" branch -q -f "$B" "$OLD"; take
row "origin only added to it: brought up to origin's" 0 "$B" "$B:$WORKED"
new; work; ahead; git -C "$R" push -q origin "$B"; git -C "$R" branch -q -D "$B"; OLDW=$WORKED
git -C "$R" checkout -q -b "$B" "$OLD"; echo other > "$R/z"; git -C "$R" add z; git -C "$R" commit -qm z; Z=$(git -C "$R" rev-parse HEAD); git -C "$R" checkout -q main
take; assert_eq "different commits here and on origin: stop, and both are as they were" "1||$Z|$OLDW" "$RC|$OUT|$(git -C "$R" rev-parse "$B")|$(git -C "$R" rev-parse "origin/$B")"
new; work; ahead; touch "$GHD/down"; take;       row "GitHub does not answer: commits are never dropped, the run goes on with them" 0 "$B" "$B:$WORKED"
new; git -C "$R" branch "$B"; ahead; git -C "$R" worktree add -q "$W/wt$SEQ" "$B"; take
row "an empty branch that another worktree uses: a new branch" 0 "$B-2" "$B-2:$MAIN"
new; git -C "$R" branch "$B"; echo TEAM > "$R/conf"; git -C "$R" add conf; git -C "$R" commit -qm conf; git -C "$R" push -q origin main
git -C "$R" reset -q --hard "$OLD"; echo conf >> "$R/.git/info/exclude"; echo MINE > "$R/conf"; take
assert_eq "a file git ignores here is in the way: stop, the file is as it was" "1|MINE" "$RC|$(cat "$R/conf")"
assert_grep "… and git names it" "conf" "$ERR"

echo "take-branch: the branch setup of idd-all"
python3 - "$PLUGIN/skills/idd-all/SKILL.md" "$W/setup.sh" <<'PY'
import re, sys
text = open(sys.argv[1], encoding='utf-8').read()
b = next(x for x in re.findall(r'```bash\n(.*?)\n```', text.split('**PR mode branch setup**', 1)[1], re.S))
open(sys.argv[2], 'w').write(re.sub(r'(?m)^  N="19" .*$', '  N=19', b) + '\nprintf "BRANCH=%s\\n" "$BRANCH"\n')
PY
setup() { OUT=$(env CLAUDE_PLUGIN_ROOT="$PLUGIN" CWD="$R" GITHUB_REPO=o/r N=19 PATH_AXIS=PR INTERACTION="$2" RESUME_BRANCH="${3:-}" "$1" ${4:+"$4"} "$W/setup.sh" 2>&1); RC=$?; }
# spec-example: idd-pr-hitl-modes / the folder is on a branch already
for sh in bash zsh; do f=""; [ "$sh" = bash ] || f=-f
  for who in unattended attended; do
    new; git -C "$R" branch "$B"; ahead; setup "$sh" "$who" "" $f
    assert_eq "$sh, $who: the name is taken by an empty branch → the run is on it" "0|$B:$MAIN" "$RC|$(git -C "$R" branch --show-current):$(git -C "$R" rev-parse HEAD)"
  done
  new; work; ahead; setup "$sh" unattended "" $f
  assert_eq "$sh: a lost RESUME_BRANCH does not start the work over" "0|$B:$WORKED" "$RC|$(git -C "$R" branch --show-current):$(git -C "$R" rev-parse HEAD)"
  new; work; ahead; git -C "$R" checkout -q "$B"; setup "$sh" unattended "$B" $f
  assert_eq "$sh: the folder is still on the branch of this issue from an earlier run → the run goes on there" "0|$B:$WORKED" "$RC|$(git -C "$R" branch --show-current):$(git -C "$R" rev-parse HEAD)"
  new; ahead; git -C "$R" checkout -q -b idd/190-other; setup "$sh" unattended "" $f
  assert_eq "$sh: on another branch the run stops, as before" "1|idd/190-other" "$RC|$(git -C "$R" branch --show-current)"
  new; work; ahead; echo "$WORKED" > "$GHD/merged"; setup "$sh" unattended "" $f
  assert_grep "$sh: the branch that was taken is the one later phases read" "→ Branch: $B-2 (checked out: $B-2)" "$OUT"
  # #404: the repository's own .gitignore shows IDD's state; only other files make the tree unclean
  new; ahead; mkdir -p "$R/.claude/.idd/state"; echo '{}' > "$R/.claude/.idd/state/idd-all-run-19.json"; setup "$sh" unattended "" $f
  assert_eq "$sh: the run's own state does not stop the branch setup" "0|$B" "$RC|$(git -C "$R" branch --show-current)"
  new; ahead; echo x > "$R/mine"; setup "$sh" unattended "" $f
  assert_eq "$sh: a file of the user does, as before" "1|main" "$RC|$(git -C "$R" branch --show-current)"
  new; git -C "$R" branch "$B"; ahead; git -C "$R" remote set-url origin "$W/none"; setup "$sh" unattended "" $f
  assert_exit "$sh: no answer from origin stops the block" 1 "$RC"
done

echo "take-branch: a title without an ASCII letter or digit (#935)"
zh() { printf '%s' "${1:-修正匯出時的錯誤}" > "$GHD/title"; }
where() { printf '%s|%s:%s' "$RC" "$(git -C "$R" branch --show-current)" "$(git -C "$R" rev-parse HEAD)"; }
new; work idd/19-; ahead; echo "$WORKED" > "$GHD/merged"; B=idd/19-; take; row "the leftover of a merged pull request on idd/19-, the name before #935: the new branch is idd/19-2" 0 "idd/19-2" "idd/19-2:$MAIN"
B=idd/19-weekly-sync
gone() { git -C "$R" push -q origin "$1"; git -C "$R" branch -q -D "$1"; git -C "$R" update-ref -d "refs/remotes/origin/$1"; }   # the branch is on origin only, and the clone does not know it
for sh in bash zsh; do f=""; [ "$sh" = bash ] || f=-f
  # spectra-scenario: idd-pr-hitl-modes / a title in Chinese gives a branch that can be pushed / the branch name of a title
  new; ahead; zh; setup "$sh" unattended "" $f
  assert_eq "$sh: a title in Chinese → idd/19, and no idd/19-" "0|idd/19:$MAIN" "$(where)"
  assert_grep "$sh: … which is the line later phases read" "→ Branch: idd/19 (checked out: idd/19)" "$OUT"
  new; ahead; zh "修正 PDF 匯出"; setup "$sh" unattended "" $f; assert_eq "$sh: a title of both → idd/19-pdf" "0|idd/19-pdf:$MAIN" "$(where)"
  new; ahead; zh " "; setup "$sh" unattended "" $f; assert_eq "$sh: a blank title (it was not read) stops before a branch is made" "1|main||" "$RC|$(git -C "$R" branch --show-current)|$(git -C "$R" branch --list 'idd/*')|"
  new; work idd/19; ahead; zh; setup "$sh" unattended "" $f; assert_eq "$sh: idd/19 is taken, with commits → the run goes on with it" "0|idd/19:$WORKED" "$(where)"
  # spectra-scenario: idd-pr-hitl-modes / a run that began under the old name goes on / the branch of an earlier version
  new; work idd/19-; ahead; zh; setup "$sh" unattended "idd/19-" $f; assert_eq "$sh: the existing-work check named idd/19- → the run goes on with it" "0|idd/19-:$WORKED" "$(where)"
  new; work idd/19-; ahead; zh; setup "$sh" unattended "" $f; assert_eq "$sh: … also when RESUME_BRANCH was lost: it does not start over on idd/19" "0|idd/19-:$WORKED" "$(where)"
  new; work idd/19-; ahead; zh; git -C "$R" checkout -q idd/19-; setup "$sh" unattended "" $f; assert_eq "$sh: … also when the folder is still on it" "0|idd/19-:$WORKED" "$(where)"
  new; git -C "$R" branch idd/19-; ahead; zh; setup "$sh" unattended "" $f; assert_eq "$sh: an idd/19- without a commit of its own is not gone on with → idd/19" "0|idd/19:$MAIN" "$(where)"
  new; work idd/19-; ahead; zh; gone idd/19-; setup "$sh" unattended "" $f; assert_eq "$sh: idd/19- with a commit that never landed is only on origin, and this clone has not fetched it → the run goes on with it" "0|idd/19-:$WORKED" "$(where)"
  new; work idd/19-; ahead; zh; git -C "$R" branch idd/19 "$OLD"; setup "$sh" unattended "" $f; assert_eq "$sh: an empty idd/19 beside it does not hide the work" "0|idd/19-:$WORKED" "$(where)"
  new; work idd/19-; ahead; zh; gone idd/19-; git -C "$R" branch idd/19 "$OLD"; setup "$sh" unattended "" $f; assert_eq "$sh: … also when the work is only on origin" "0|idd/19-:$WORKED" "$(where)"
  new; git -C "$R" branch idd/19 "$OLD"; ahead; zh; git -C "$R" branch idd/19- "$OLD"; setup "$sh" unattended "" $f; assert_eq "$sh: both without a commit of their own → idd/19" "0|idd/19:$MAIN" "$(where)"
  new; work idd/19-; ahead; zh; git -C "$R" push -q origin idd/19-:main 2> /dev/null || { git -C "$R" checkout -q idd/19-; git -C "$R" merge -q --no-edit main; git -C "$R" push -q origin idd/19-:main; git -C "$R" checkout -q main; }
  NEWEST=$(git -C "$O" rev-parse main); git -C "$R" update-ref refs/remotes/origin/main "$MAIN"; setup "$sh" unattended "" $f
  assert_eq "$sh: the work of idd/19- landed, and the clone's origin/main does not show it yet → idd/19, from the newest default branch" "0|idd/19:$NEWEST" "$(where)"
  new; work idd/19-; ahead; zh; gone idd/19-; git -C "$R" fetch -q origin; git -C "$O" update-ref -d refs/heads/idd/19-; setup "$sh" unattended "" $f; assert_eq "$sh: idd/19- was deleted on origin and only the tracking ref is left → idd/19" "0|idd/19:$MAIN" "$(where)"
  both() { new; work idd/19-; OLDW=$WORKED; git -C "$R" checkout -q -b idd/19 "$OLD"; git -C "$R" commit -q --allow-empty -m "v (#19)"; NOW=$(git -C "$R" rev-parse HEAD); git -C "$R" checkout -q main; ahead; zh; }
  both; setup "$sh" unattended "" $f
  assert_eq "$sh: both have commits of their own → stop on the default branch, and both are as they were" "1|main:$MAIN|$NOW|$OLDW" "$(where)|$(git -C "$R" rev-parse idd/19)|$(git -C "$R" rev-parse idd/19-)"
  assert_grep "$sh: … and it names both and says what to do" "idd/19 and idd/19- both have commits that are not on origin/main" "$OUT"
  both; gone idd/19-; setup "$sh" unattended "" $f; assert_eq "$sh: … also when one of them is only on origin" "1|main:$MAIN" "$(where)"
  both; setup "$sh" unattended idd/19 $f; assert_eq "$sh: both, and the existing-work check named idd/19 → the run goes on with it" "0|idd/19:$NOW" "$(where)"
done
print_summary "take-branch"
