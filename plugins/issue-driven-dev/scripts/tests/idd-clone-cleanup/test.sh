#!/usr/bin/env bash
# idd-clone-cleanup — `idd-clone.py list` and `cleanup` (#836): the clone idd-implement Step 0.4 made for an issue
# stayed on disk after the close, and nothing listed it. cleanup is the one place that deletes a folder which can
# hold work that exists nowhere else, so every case below that is not "all of it is on origin" must keep the folder.
#
# Self-contained: throwaway repositories, a bare repository as origin, no network.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SCRIPT="$PLUGIN/scripts/idd-clone.py"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
trap 'git_fixture_cleanup' EXIT
WORK=$(git_fixture_mktemp) || exit 1

echo "idd-clone-cleanup: list and cleanup of the standalone clone"

SEQ=0
new_main() {   # sets M (the main folder), O (its origin) and D (a fresh clone of issue $1, default 7)
  SEQ=$((SEQ + 1)); N="${1:-7}"
  O="$WORK/origin$SEQ.git"; M="$WORK/main$SEQ"
  git_fixture_init "$O" --bare -b main
  git_fixture_init "$M" -b main
  git -C "$M" config user.email dev@example.test
  git -C "$M" config user.name "Dev Example"
  git -C "$M" remote add origin "$O"
  echo seed > "$M/seed.txt"; echo 'build/' > "$M/.gitignore"; git -C "$M" add seed.txt .gitignore; git -C "$M" commit -qm seed
  git -C "$M" push -q origin main
  M="$(git -C "$M" rev-parse --show-toplevel)"
  D="$(python3 "$SCRIPT" create "$N" --repo-root "$M" 2>/dev/null | tail -1)"
  [ -n "$D" ] && [ -d "$D/.git" ] || { echo "FATAL: the fixture clone was not made"; exit 1; }
}
run() { OUT="$(python3 "$SCRIPT" "$@" 2>"$WORK/err")"; RC=$?; ERR="$(cat "$WORK/err")"; }
clean() { run cleanup "$N" --repo-root "$M"; }
commit_in() { echo "$2" >> "$1/work.txt"; git -C "$1" add work.txt; git -C "$1" commit -qm "$2"; }
kept() {   # name, a word of the reason
  assert_exit "$1: exit 5" 5 "$RC"
  assert_eq "$1: stdout says kept" "kept $D" "$OUT"
  assert_true "$1: the folder is still there" "[ -d '$D/.git' ]"
  assert_grep "$1: the reason is printed" "$2" "$ERR"
}
removed() {   # name
  assert_exit "$1: exit 0" 0 "$RC"
  assert_eq "$1: stdout says removed" "removed $D" "$OUT"
  assert_true "$1: the folder is gone" "[ ! -e '$D' ]"
  assert_eq "$1: nothing else is left next to it" "" "$(ls -A "$M/.claude/worktrees")"
}

# spec-example: concurrent-session-tree-lock / when cleanup removes the clone
# --- removed: everything is on origin ----------------------------------------
new_main; clean; removed "a clone with nothing of its own"
assert_grep "…and it says where it was" "removed the clone of #7" "$ERR"
assert_eq "the main folder's status shows nothing" "" "$(git -C "$M" status --porcelain)"

new_main; mkdir -p "$M/.claude/.idd"; printf '{"ci":{"command":"true"}}' > "$M/.claude/.idd/local.json"
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o600)' "$M/.claude/.idd/local.json"
rm -rf "$D"; D="$(python3 "$SCRIPT" create 7 --repo-root "$M" 2>/dev/null | tail -1)"
mkdir -p "$D/build"; echo o > "$D/build/out.o"
assert_true "fixture: the clone holds the copied config and build output, both ignored" "[ -f '$D/.claude/.idd/local.json' ] && [ -z \"\$(git -C '$D' status --porcelain)\" ]"
clean; removed "a clone that holds only files git ignores"

new_main; git -C "$D" checkout -q -b idd/7-x; commit_in "$D" one; git -C "$D" push -q origin idd/7-x
clean; removed "a branch whose commits are on origin"

# squash merge: the branch is gone from origin, the local commits are on no branch there, but origin still names the tip
new_main; git -C "$D" checkout -q -b idd/7-x; commit_in "$D" one; git -C "$D" push -q origin idd/7-x
TIP="$(git -C "$D" rev-parse HEAD)"
git -C "$O" update-ref refs/pull/3/head "$TIP"; git -C "$O" update-ref -d refs/heads/idd/7-x
clean; removed "a branch deleted on origin whose tip origin still names (refs/pull/<n>/head)"

new_main; git -C "$D" checkout -q -b idd/7-x; commit_in "$D" one; git -C "$D" push -q origin idd/7-x
git -C "$O" update-ref -d refs/heads/idd/7-x
clean; kept "a branch deleted on origin that nothing there names" "refs/heads/idd/7-x has 1 commit"

new_main; run cleanup 99 --repo-root "$M"
assert_exit "no clone of that issue: exit 0" 0 "$RC"
assert_eq "no clone of that issue: stdout says absent" "absent $M/.claude/worktrees/clone-99" "$OUT"
assert_true "…and the clone of the other issue is untouched" "[ -d '$D/.git' ]"

# --- kept: something would be lost --------------------------------------------
new_main; echo wip > "$D/new.txt"; clean; kept "an untracked file" "1 untracked file"
new_main; echo more >> "$D/seed.txt"; clean; kept "a changed tracked file" "1 uncommitted change"
new_main; echo more >> "$D/seed.txt"; git -C "$D" add seed.txt; clean; kept "a staged change" "1 uncommitted change"
new_main; commit_in "$D" local; clean; kept "a commit on the default branch that was not pushed" "refs/heads/main has 1 commit"
new_main; git -C "$D" checkout -q -b side; commit_in "$D" a; commit_in "$D" b; git -C "$D" checkout -q main
clean; kept "another local branch with commits of its own" "refs/heads/side has 2 commit"
new_main; git -C "$D" checkout -q -b idd/7-x; commit_in "$D" one; git -C "$D" push -q origin idd/7-x; commit_in "$D" two
clean; kept "a pushed branch with one more commit" "refs/heads/idd/7-x has 1 commit"
new_main; commit_in "$D" one; git -C "$D" tag keep; git -C "$D" reset -q --hard HEAD~1
clean; kept "a tag on a commit origin does not have" "refs/tags/keep has 1 commit"
new_main; echo more >> "$D/seed.txt"; git -C "$D" stash -q; clean; kept "a stash" "1 stash entry"
new_main; git -C "$D" checkout -q --detach; clean; kept "a detached HEAD" "HEAD is detached"
new_main; commit_in "$D" one; git -C "$D" checkout -q --detach; git -C "$D" branch -f main origin/main
clean; kept "a detached HEAD whose commit no branch has" "HEAD is detached"
new_main; git -C "$D" worktree add -q -b other "$WORK/wt-of-clone$SEQ" main
clean; kept "a clone with a linked worktree of its own" "linked worktrees of its own"
new_main; : > "$D/.git/MERGE_HEAD"; clean; kept "a merge under way" "under way"

# a change idd-plan discarded in the clone is kept in its git directory, and nowhere else (#497)
new_main; mkdir -p "$D/.git/idd-discarded-changes"; clean; removed "an empty folder for discarded changes does not keep it"
new_main; mkdir -p "$D/.git/idd-discarded-changes/idd-7-x-20261224T000000Z"; clean
kept "a discarded change in its git directory" "idd-7-x-20261224T000000Z in .git/idd-discarded-changes exists only in the clone"
new_main; echo x > "$D/.git/idd-discarded-changes"; clean; kept "that place cannot be read as a folder" ".git/idd-discarded-changes could not be read"

# origin cannot be reached: what it has is not known
new_main; mv "$O" "$O.away"; clean; kept "origin cannot be fetched" "could not be fetched"
mv "$O.away" "$O"; clean; removed "…and once origin answers again it goes"

# a submodule that was checked out
new_main
S="$WORK/sub$SEQ"; git_fixture_init "$S" -b main; echo s > "$S/s.txt"; git -C "$S" add s.txt
git -C "$S" -c user.email=dev@example.test -c user.name=Dev commit -qm s
git -C "$D" -c protocol.file.allow=always submodule --quiet add "$S" deps/lib
git -C "$D" commit -qm "add submodule"; git -C "$D" push -q origin main
clean; kept "a clone with a checked-out submodule" "submodules that were checked out"

# the tree lock of a session that is alive, and of one that is gone
new_main
bash "$PLUGIN/scripts/idd-tree-lock.sh" acquire --repo "$D" --id other-session --pid "$$" >/dev/null 2>&1
assert_true "fixture: the clone holds a tree lock" "[ -f '$D/.claude/.idd/tree-lock' ]"
clean; kept "a live session holds the tree lock of the clone" "holds its tree lock"
printf 'holder=ghost\npid=999999\nheartbeat=z\nepoch=100\n' > "$D/.claude/.idd/tree-lock"
clean; removed "the lock of a session that is gone does not keep it"

# the run that works in the clone does not remove the folder it stands in
new_main; run cleanup 7 --repo-root "$D"; kept "called with the clone as --repo-root" "this run works in it"
mkdir -p "$D/sub"; OUT="$(cd "$D/sub" && python3 "$SCRIPT" cleanup 7 --repo-root "$M" 2>"$WORK/err")"; RC=$?; ERR="$(cat "$WORK/err")"
rmdir "$D/sub"; kept "called from a shell that stands in the clone" "this run works in it"

# --- exit 4: not a folder this helper made -----------------------------------
new_main; rm -f "$D/.git/idd-clone-mark"; clean
assert_exit "a folder without the mark: exit 4" 4 "$RC"
assert_true "a folder without the mark is still there" "[ -d '$D/.git' ]"
assert_eq "a folder without the mark: stdout is empty" "" "$OUT"
new_main; printf '{"issue": 8, "root": "%s"}' "$M" > "$D/.git/idd-clone-mark"; clean
assert_exit "a mark for another issue: exit 4" 4 "$RC"
assert_true "…and the folder is still there" "[ -d '$D/.git' ]"
new_main; printf '{"issue": 7, "root": "%s"}' "$WORK" > "$D/.git/idd-clone-mark"; clean
assert_exit "a mark for another main folder: exit 4" 4 "$RC"
new_main; git -C "$D" remote set-url origin "$WORK/elsewhere.git"; clean
assert_exit "another origin: exit 4" 4 "$RC"
assert_true "…and the folder is still there" "[ -d '$D/.git' ]"
new_main; mv "$D" "$WORK/real$SEQ"; ln -s "$WORK/real$SEQ" "$D"; clean
assert_exit "the place is a symbolic link: exit 4" 4 "$RC"
assert_true "…and what it points at is untouched" "[ -d '$WORK/real$SEQ/.git' ] && [ -L '$D' ]"
new_main; mv "$M/.claude/worktrees" "$WORK/wts$SEQ"; ln -s "$WORK/wts$SEQ" "$M/.claude/worktrees"; clean
assert_exit ".claude/worktrees is a symbolic link: exit 4" 4 "$RC"
assert_true "…and the clone behind it is untouched" "[ -d '$WORK/wts$SEQ/clone-7/.git' ]"
new_main; rm -rf "$D"; mkdir -p "$D"; echo x > "$D/file"; clean
assert_exit "a plain folder at the place: exit 4" 4 "$RC"
assert_true "…and its file is still there" "[ -f '$D/file' ]"

# --- usage ----------------------------------------------------------------------
new_main
run cleanup abc --repo-root "$M"; assert_exit "cleanup: not a number is exit 2" 2 "$RC"
run cleanup 7; assert_exit "cleanup without --repo-root: exit 2" 2 "$RC"
run cleanup 7 --repo-root "$M" --force; assert_exit "cleanup has no --force: exit 2" 2 "$RC"
assert_true "…and nothing was removed by a call that is a usage error" "[ -d '$D/.git' ]"
run cleanup 7 --repo-root "$WORK"; assert_exit "cleanup outside a repository: exit 3" 3 "$RC"

# --- list -------------------------------------------------------------------------
# spec-example: concurrent-session-tree-lock / what list says about each clone
new_main 12
D12="$D"; D5="$(python3 "$SCRIPT" create 5 --repo-root "$M" 2>/dev/null | tail -1)"
echo wip > "$D5/new.txt"; echo more >> "$D5/seed.txt"; commit_in "$D12" local; git -C "$D12" checkout -q -b idd/12-x
mkdir -p "$M/.claude/worktrees/clone-77"; git -C "$M" worktree add -q -b idd/3-x "$M/.claude/worktrees/idd-3" main
run list --repo-root "$M"
assert_exit "list: exit 0" 0 "$RC"
assert_eq "list: one line for each clone this helper made, by name" "#12 #5" "$(printf '%s\n' "$OUT" | cut -f1 | tr '\n' ' ' | sed 's/ $//')"
L5="$(printf '%s\n' "$OUT" | grep "^#5	")"; L12="$(printf '%s\n' "$OUT" | grep "^#12	")"
assert_eq "list: the directory" "$D5" "$(printf '%s' "$L5" | cut -f2)"
assert_eq "list: the branch" "idd/12-x" "$(printf '%s' "$L12" | cut -f3)"
assert_eq "list: one changed file and one untracked file" "changes=1+1" "$(printf '%s' "$L5" | cut -f4)"
assert_eq "list: no commit of its own" "unpushed=0" "$(printf '%s' "$L5" | cut -f5)"
assert_eq "list: a clean tree" "changes=0+0" "$(printf '%s' "$L12" | cut -f4)"
assert_eq "list: one commit that no remote-tracking ref reaches" "unpushed=1" "$(printf '%s' "$L12" | cut -f5)"
run list --repo-root "$D5"
assert_eq "list from inside a clone lists the clones of the main folder" "#12 #5" "$(printf '%s\n' "$OUT" | cut -f1 | tr '\n' ' ' | sed 's/ $//')"
BEFORE="$(git -C "$D12" for-each-ref | cksum)"; run list --repo-root "$M"
assert_eq "list changes no ref of a clone" "$BEFORE" "$(git -C "$D12" for-each-ref | cksum)"
new_main; rm -rf "$D"; run list --repo-root "$M"
assert_exit "list with no clone: exit 0" 0 "$RC"
assert_eq "list with no clone prints nothing" "" "$OUT"
run list; assert_exit "list without --repo-root: exit 2" 2 "$RC"

# --- a clone at a given place (#880) ------------------------------------------------
# spectra-scenario: concurrent-session-tree-lock / A session that may write only in its worktree / what finds a clone at a given place
at_place() { new_main; rm -rf "$D"; D="$(python3 "$SCRIPT" create 7 --repo-root "$M" --dir "$WORK/place$SEQ/c" 2>/dev/null | tail -1)"; }
at_place; assert_true "fixture: the clone is where it was put" "[ -d '$D/.git' ] && [ ! -e '$M/.claude/worktrees/clone-7' ]"
run list --repo-root "$M"; assert_eq "list names it" "#7 $D" "$(printf '%s\n' "$OUT" | cut -f1,2 | tr '\t' ' ')"
run list --repo-root "$D"; assert_eq "…also from inside it" "#7" "$(printf '%s\n' "$OUT" | cut -f1)"
echo wip > "$D/new.txt"; clean; kept "given place, an untracked file" "1 untracked file"; rm "$D/new.txt"
run cleanup 7 --repo-root "$D"; kept "given place, called from inside" "this run works in it"
clean; assert_eq "given place, everything on origin: removed" "0 removed $D" "$RC $OUT"
assert_true "…it is gone, and nothing is left next to it" "[ ! -e '$D' ] && [ -z \"\$(ls -A '$WORK/place$SEQ')\" ]"
assert_eq "…and so is its record" "" "$(git config --file "$M/.git/idd-clone-places" --get clone.7.dir)"
clean; assert_eq "…a second cleanup finds nothing" "0 absent $M/.claude/worktrees/clone-7" "$RC $OUT"
at_place; mv "$D" "$D.away"; clean; assert_eq "its folder is not there now: absent" "0 absent $M/.claude/worktrees/clone-7" "$RC $OUT"
assert_grep "…it says where it was put" "put the clone of #7 at $D, and it is not there now" "$ERR"
assert_eq "…and the place stays recorded" "$D" "$(git config --file "$M/.git/idd-clone-places" --get clone.7.dir)"
( cd "$M" && git clone -q "$O" .claude/worktrees/clone-7 2>/dev/null ) && printf '{"issue": 7, "root": "%s"}' "$M" > "$M/.claude/worktrees/clone-7/.git/idd-clone-mark"
clean; assert_eq "…a clone at the usual place is removed" "0 removed $M/.claude/worktrees/clone-7" "$RC $OUT"
assert_eq "…and the record of the other place is still there" "$D" "$(git config --file "$M/.git/idd-clone-places" --get clone.7.dir)"
mv "$D.away" "$D"; clean; assert_eq "…the folder is back: it is found and removed" "0 removed $D" "$RC $OUT"
at_place; rm -f "$D/.git/idd-clone-mark"; clean; assert_exit "given place, a folder without the mark: exit 4" 4 "$RC"
assert_true "…and it is still there" "[ -d '$D/.git' ]"
at_place; mv "$WORK/place$SEQ" "$WORK/moved$SEQ"; ln -s "$WORK/moved$SEQ" "$WORK/place$SEQ"; clean
assert_exit "given place, now behind a symbolic link: exit 4" 4 "$RC"; assert_true "…and it is still there" "[ -d '$WORK/moved$SEQ/c/.git' ]"
at_place; printf '[broken' > "$M/.git/idd-clone-places"; clean
assert_exit "a record that cannot be read: exit 3, not absent" 3 "$RC"; assert_eq "…stdout is empty" "" "$OUT"

# --- nothing that exists only in the clone goes with it (review of PR #860) -------------------
# The check changes no ref of the clone: the fetch before it pruned origin's remote-tracking refs and could prune tags
# (fetch.pruneTags; git 2.55 does not apply it to the explicit refspec the helper passed, other versions may).
new_main; git -C "$D" checkout -q -b idd/7-x; commit_in "$D" one; git -C "$D" push -q origin idd/7-x
git -C "$D" push -q origin idd/7-x:extra; git -C "$D" fetch -q origin; git -C "$O" update-ref -d refs/heads/extra
commit_in "$D" only-here; git -C "$D" tag keep-me; git -C "$D" reset -q --hard HEAD~1
git -C "$D" config fetch.prune true; git -C "$D" config fetch.pruneTags true
REFS_BEFORE="$(git -C "$D" for-each-ref --format='%(objectname) %(refname)')"
clean; kept "a tag of an unpushed commit, with fetch.prune and fetch.pruneTags set" "refs/tags/keep-me"
assert_eq "…and the check changed no ref of the clone" "$REFS_BEFORE" "$(git -C "$D" for-each-ref --format='%(objectname) %(refname)')"

# Work that appears while origin is asked: the local check came first and was not made again before the delete.
# origin's upload-pack is a wrapper that writes into the clone, then does its job; fetch and ls-remote both run it.
up_wrapper() { # file, shell line run first
  printf '#!/bin/sh\n%s\nexec git-upload-pack "$@"\n' "$2" > "$1"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$1"; }
new_main; up_wrapper "$WORK/up-late.sh" "echo late > '$D/late.txt'"
git -C "$D" config remote.origin.uploadpack "$WORK/up-late.sh"
clean; kept "an untracked file written while origin was asked" "changed while"
assert_true "…the file is still there" "[ -f '$D/late.txt' ]"
new_main; up_wrapper "$WORK/up-ref.sh" "git -C '$D' branch -f late HEAD"
git -C "$D" config remote.origin.uploadpack "$WORK/up-ref.sh"
clean; kept "a branch made while origin was asked (its commit is on origin: only the second look sees it)" "changed while"
# A session that asks for the clone's tree lock while cleanup runs is refused: cleanup holds it until the end.
new_main; up_wrapper "$WORK/up-lock.sh" "bash '$PLUGIN/scripts/idd-tree-lock.sh' acquire --repo '$D' --id other-session --pid $$ >/dev/null 2>&1; echo \$? >> '$WORK/lock-rc'"
git -C "$D" config remote.origin.uploadpack "$WORK/up-lock.sh"; rm -f "$WORK/lock-rc"
clean; removed "a clone another session asked to lock while it was checked"
assert_eq "…that session was refused the lock (3: held by a live session)" "3" "$(sort -u "$WORK/lock-rc" 2>/dev/null | tr '\n' ' ' | sed 's/ $//')"

# What IDD keeps under .claude/.idd of the clone and git ignores: the correction archive of /idd-edit --correct above
# all. Only what the closed list of the helper names as made again on demand goes with the folder.
IDDA=".claude/.idd/arch""ive"
new_main; mkdir -p "$D/$IDDA/edits"; echo before > "$D/$IDDA/edits/c1.md"
echo "$IDDA/" >> "$D/.git/info/exclude"
assert_eq "fixture: the correction archive is ignored" "" "$(git -C "$D" status --porcelain)"
clean; kept "a correction archive only the clone holds" "$IDDA"
new_main; mkdir -p "$D/.claude/.idd/state"; echo '{}' > "$D/.claude/.idd/state/run-7.json"
clean; kept "a run state only the clone holds" ".claude/.idd/state/run-7.json"
new_main; mkdir -p "$D/.claude/.idd/attachments/7"; echo png > "$D/.claude/.idd/attachments/7/a.png"
echo '.claude/.idd/attachments/' >> "$D/.git/info/exclude"
clean; kept "attachments only the clone holds" ".claude/.idd/attachments"
SUBATT=packages/x/.claude/.idd/attachments/issue-7   # where a run with --cwd packages/x keeps them (#420)
new_main; mkdir -p "$D/$SUBATT"; echo png > "$D/$SUBATT/照片 a.png"; echo '**/.claude/.idd/attachments/*/*' >> "$D/.git/info/exclude"
assert_eq "fixture: git shows nothing of an attachment in a subfolder" "" "$(git -C "$D" status --porcelain)"
clean; kept "an attachment in a subfolder that only the clone holds" "$SUBATT/照片 a.png exists only in the clone"
new_main; echo '**/.claude/.idd/attachments/*/*' >> "$D/.git/info/exclude"; mkdir -p "$WORK/att$SEQ"; REAL_GIT="$(command -v git)"
printf '#!/bin/sh\ncase " $* " in *" ls-remote "*) mkdir -p "%s"; echo n > "%s/a.png" ;; esac\nexec "%s" "$@"\n' "$D/$SUBATT" "$D/$SUBATT" "$REAL_GIT" > "$WORK/att$SEQ/git"
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$WORK/att$SEQ/git"
OUT="$(PATH="$WORK/att$SEQ:$PATH" python3 "$SCRIPT" cleanup 7 --repo-root "$M" 2>"$WORK/err")"; RC=$?; ERR="$(cat "$WORK/err")"
kept "an attachment in a subfolder that appears while origin is asked" "it changed while it was checked"
new_main; mkdir -p "$D/.claude/.idd/state" "$D/.claude/.idd/verify-engine"
echo '{}' > "$D/.claude/.idd/state/idd-ci-gate-$(printf '%040d' 7).json"; echo x > "$D/.claude/.idd/verify-engine/engine.js"
echo '.claude/.idd/verify-engine/' >> "$D/.git/info/exclude"
clean; removed "a clone that holds only a CI gate result and the copy of the verify engine (both made again on demand)"
new_main; mkdir -p "$M/.claude/.idd"; printf '{"ci":{"command":"true"}}' > "$M/.claude/.idd/local.json"
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o600)' "$M/.claude/.idd/local.json"
rm -rf "$D"; D="$(python3 "$SCRIPT" create 7 --repo-root "$M" 2>/dev/null | tail -1)"
printf '{"ci":{"command":"make test"}}' > "$D/.claude/.idd/local.json"
clean; kept "a config the clone changed" ".claude/.idd/local.json"

# --- another repository in an ignored folder of the clone (review of #880) ---------------
# spectra-scenario: concurrent-session-tree-lock / A clone with another repository in it / which repositories keep the folder around them
new_main; run create 8 --repo-root "$M" --dir "$WORK/apart$SEQ"; mkdir -p "$D/build"; mv "$OUT" "$D/build/c8"
clean; kept "another clone of idd-clone.py in build/" "build/c8 is a clone made with idd-clone.py"
new_main; mkdir -p "$D/build"; git clone -q "$O" "$D/build/x" 2>/dev/null
assert_eq "fixture: git shows nothing of it" "" "$(git -C "$D" status --porcelain)"
git -C "$D/build/x" config user.email dev@example.test; git -C "$D/build/x" config user.name Dev; commit_in "$D/build/x" one
clean; kept "a repository in build/ with a commit that was not pushed" "build/x is a repository with 1 commit(s) no remote-tracking ref reaches"
git -C "$D/build/x" push -q origin main; git -C "$D/build/x" checkout -q --detach; commit_in "$D/build/x" two; clean; kept "…on a detached HEAD" "with 1 commit(s)"
git -C "$D/build/x" checkout -q main; echo wip > "$D/build/x/new.txt"; clean; kept "…with an untracked file" "changes or untracked files"
git -C "$D/build/x" add new.txt; git -C "$D/build/x" stash -q; clean; kept "…with a stash" "no remote-tracking ref reaches"
new_main; mkdir -p "$D/build"; git -C "$M" worktree add -q --detach "$D/build/wt" main; clean; kept "a linked worktree of the main folder in build/" "build/wt is a linked worktree"
new_main; mkdir -p "$D/build/broken/.git"; clean; kept "a .git folder git cannot read" "build/broken is a repository git cannot read"
new_main; mkdir -p "$D/build"; git clone -q --bare "$O" "$D/build/b" 2>/dev/null; clean; kept "a bare repository in build/" "build/b is a bare repository"
new_main; mkdir -p "$D/build"; git clone -q --mirror "$O" "$D/build/repositories" 2>/dev/null; git clone -q "$D/build/repositories" "$D/build/checkout" 2>/dev/null
git -C "$D/build/checkout" checkout -q --detach
clean; removed "a package cache and a checkout from it, with nothing of their own"
new_main; run create 8 --repo-root "$D" --dir "$WORK/from$SEQ"; clean; kept "a clone that is the main folder of another one" "it is the main folder of the clones #8 at"
# a repository that appears while origin is asked
new_main; mkdir -p "$WORK/late$SEQ" "$D/build"; REAL_GIT="$(command -v git)"
printf '#!/bin/sh\ncase " $* " in *" ls-remote "*) [ -e "%s/x" ] || { "%s" clone -q "%s" "%s/x" 2>/dev/null; echo n > "%s/x/n"; } ;; esac\nexec "%s" "$@"\n' "$D/build" "$REAL_GIT" "$O" "$D/build" "$D/build" "$REAL_GIT" > "$WORK/late$SEQ/git"
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$WORK/late$SEQ/git"
OUT="$(PATH="$WORK/late$SEQ:$PATH" python3 "$SCRIPT" cleanup 7 --repo-root "$M" 2>"$WORK/err")"; RC=$?; ERR="$(cat "$WORK/err")"
kept "a repository with a file of its own that appears while origin is asked" "it changed while it was checked"

# --- idd-close Step 6.7, as written ------------------------------------------------
# spec-example: concurrent-session-tree-lock / the clone at the close
CLOSE="$PLUGIN/skills/idd-close/SKILL.md"
STEP="$(awk '/^### Step 6\.7: /{f=1; next} f && /^### Step /{f=0} f' "$CLOSE")"
# The block carries its own values (#414): the placeholders are filled in, as the person running the close does.
printf '%s\n' "$STEP" | awk '/^NUMBER=.<N>.; CWD=.<CWD>./{f=1} f&&/^```/{exit} f' > "$WORK/gc-raw.sh"
require "Step 6.7 has a block that calls the clone cleanup" grep -q 'idd-clone.py' "$WORK/gc-raw.sh"
fill_gc() { sed -e "s|'<N>'|'7'|" -e "s|'<CWD>'|'$M'|" "$WORK/gc-raw.sh" > "$WORK/gc.sh"; }
mkdir -p "$WORK/no-plugin/scripts"; cp "$PLUGIN/scripts/block-values.py" "$WORK/no-plugin/scripts/"   # an older plugin: no idd-clone.py
WT_AT="$(printf '%s\n' "$STEP" | grep -n '^WT_HELPER=' | head -1 | cut -d: -f1)"
CL_AT="$(printf '%s\n' "$STEP" | grep -n '^CLONE_HELPER=' | head -1 | cut -d: -f1)"
assert_true "…before the block of the worktree cleanup, which keeps a worktree that holds the clone (#880)" "[ -n '$WT_AT' ] && [ -n '$CL_AT' ] && [ '$CL_AT' -lt '$WT_AT' ]"
new_main; rm -rf "$D"; W7="$(bash "$PLUGIN/scripts/idd-worktree.sh" create 7 --slug s --repo-root "$M" 2>/dev/null)"
D="$(python3 "$SCRIPT" create 7 --repo-root "$M" --dir "$W7/.claude/worktrees/clone-7" 2>/dev/null | tail -1)"; fill_gc
{ cat "$WORK/gc.sh"; printf '%s\n' "$STEP" | awk '/^WT_HELPER=/{f=1} f&&/^```/{exit} f'; } > "$WORK/both.sh"
G_OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$WORK/both.sh" 2>&1)"; RC=$?
assert_true "the step as written removes the clone in the worktree, then the worktree" "[ '$RC' = 0 ] && [ -n '$D' ] && [ ! -e '$W7' ]"
for sh in bash zsh; do
  shp="$(command -v "$sh")" || continue; nf=(); [ "$sh" = bash ] || nf=(-f)
  new_main
  G_OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" "$shp" ${nf[@]+"${nf[@]}"} "$WORK/gc-raw.sh" 2>&1)"; RC=$?
  assert_exit "$sh: the block as written, values not filled in, stops" 1 "$RC"
  assert_true "$sh: …and removes nothing" "[ -d '$D/.git' ]"
  fill_gc
  G_OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" "$shp" ${nf[@]+"${nf[@]}"} "$WORK/gc.sh" 2>&1)"; RC=$?
  assert_exit "$sh: the step ends with 0 when the clone is removed" 0 "$RC"
  assert_true "$sh: …and the clone is gone" "[ ! -e '$D' ]"
  new_main; fill_gc; echo wip > "$D/new.txt"
  G_OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" "$shp" ${nf[@]+"${nf[@]}"} "$WORK/gc.sh" 2>&1)"; RC=$?
  assert_exit "$sh: the step ends with 0 when the clone is kept" 0 "$RC"
  assert_true "$sh: …the clone is there" "[ -d '$D/.git' ]"
  assert_grep "$sh: …and the reason is shown" "untracked file" "$G_OUT"
  G_OUT="$(CLAUDE_PLUGIN_ROOT="$WORK/no-plugin" "$shp" ${nf[@]+"${nf[@]}"} "$WORK/gc.sh" 2>&1)"; RC=$?
  assert_exit "$sh: the step ends with 0 when the helper is missing" 0 "$RC"
done
REF="$PLUGIN/references/worktree-isolation.md"
assert_output_grep "the reference names cleanup" 'idd-clone.py" cleanup <N>' "$REF"
refute_grep "the reference no longer says the clone is never removed" "clone 不會自動刪除" "$(cat "$REF")"
assert_output_grep "the place the clone is moved to before it is removed is registered" ".clone-<N>.gone-" "$PLUGIN/references/working-tree-writers.md"

print_summary "idd-clone-cleanup"
