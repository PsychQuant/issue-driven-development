#!/usr/bin/env bash
# catch-up — the branch holds the default branch before each verify round (#619). Real git, a local bare origin.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
W=$(git_fixture_mktemp) || exit 1
SEQ=0
new() { # → R on idd/7-x with one commit of its own
  SEQ=$((SEQ + 1)); O="$W/o$SEQ.git"; R="$W/r$SEQ"
  git_fixture_init "$O" --bare -b main; git_fixture_init "$R" -b main
  git -C "$R" config user.email d@example.test; git -C "$R" config user.name D; git -C "$R" remote add origin "$O"
  echo a > "$R/a"; git -C "$R" add a; git -C "$R" commit -qm a; git -C "$R" push -q origin main
  git -C "$R" checkout -q -b idd/7-x; echo w > "$R/w"; git -C "$R" add w; git -C "$R" commit -qm "w (#7)"; TIP=$(git -C "$R" rev-parse HEAD)
}
lands() { # file → another pull request lands on origin's main
  local d="$W/other$SEQ"; git clone -q "$O" "$d"; git -C "$d" config user.email o@example.test; git -C "$d" config user.name O
  echo theirs > "$d/$1"; git -C "$d" add "$1"; git -C "$d" commit -qm "other"; git -C "$d" push -q origin main
}
up() { OUT=$(bash "$PLUGIN/scripts/catch-up.sh" --cwd "$R" --issue 7 --default main 2> "$W/err"); RC=$?; }
word() { printf '%s\n' "$OUT" | sed -n 's/^→ Catch up: \([a-z]*\) — .*/\1/p'; }
head_of() { git -C "$R" rev-parse HEAD; }

# spec-example: idd-pr-hitl-modes / the branch before a verify round
new; up;                 assert_eq "nothing landed" "0|current|$TIP" "$RC|$(word)|$(head_of)"
new; lands z; up;        assert_eq "another pull request landed: merged" "0|merged" "$RC|$(word)"
assert_eq "… the branch holds both, and the close stage no longer finds it behind" "w theirs $(git -C "$R" rev-parse origin/main)" \
  "$(cat "$R/w") $(cat "$R/z") $(git -C "$R" merge-base origin/main HEAD)"
assert_eq "… no commit was rewritten" "$TIP" "$(git -C "$R" rev-parse HEAD^1)"
assert_grep "… the merge commit names the issue" "(#7)" "$(git -C "$R" log -1 --format=%s)"
assert_eq "… what verify reads is the work of the issue only" "w" "$(git -C "$R" diff --name-only origin/main...HEAD)"
up;                      assert_eq "asked again: current" "0|current" "$RC|$(word)"
new; lands w; up;        assert_eq "a conflict: taken back, the run goes on" "0|conflict|$TIP|" "$RC|$(word)|$(head_of)|$(git -C "$R" status --porcelain)"
assert_grep "… and the files are named" "both changed: w" "$OUT"
new; lands z; echo more >> "$R/w"; up
assert_eq "uncommitted changes: skipped, and they are as they were" "0|skipped|$TIP| M w" "$RC|$(word)|$(head_of)|$(git -C "$R" status --porcelain)"
new; lands z; echo note > "$R/untracked"; up; assert_eq "an untracked file is no reason to skip" "0|merged" "$RC|$(word)"
new; lands conf; echo conf >> "$R/.git/info/exclude"; echo MINE > "$R/conf"; up
assert_eq "a file git ignores is in the way: skipped, the file is as it was" "0|skipped|$TIP|MINE" "$RC|$(word)|$(head_of)|$(cat "$R/conf")"
new; lands_in() { local d="$W/other$SEQ"; git clone -q "$O" "$d"; git -C "$d" config user.email o@example.test; git -C "$d" config user.name O
  mkdir -p "$d/conf"; echo theirs > "$d/conf/y"; git -C "$d" add conf; git -C "$d" commit -qm other; git -C "$d" push -q origin main; }
lands_in; echo conf >> "$R/.git/info/exclude"; echo MINE > "$R/conf"; up
assert_eq "an ignored file stands where the default branch has a folder: skipped, the file is as it was" "0|skipped|$TIP|MINE" "$RC|$(word)|$(head_of)|$(cat "$R/conf" 2>&1)"
new; lands z; git -C "$R" config remote.origin.fetch '+refs/heads/release:refs/remotes/origin/release'; git -C "$R" update-ref refs/remotes/origin/main "$(git -C "$R" rev-parse main)"; up
assert_eq "a refspec that leaves the default branch out: what was fetched is merged, not the old remote-tracking branch" "0|merged|theirs" "$RC|$(word)|$(cat "$R/z" 2>&1)"
new; lands z; git -C "$R" remote set-url origin "$W/none"; up; assert_eq "origin does not answer: skipped" "0|skipped|$TIP" "$RC|$(word)|$(head_of)"
new; git -C "$R" checkout -q main; up; assert_eq "not on a branch of the issue: skipped" "0|skipped" "$RC|$(word)"
bash "$PLUGIN/scripts/catch-up.sh" --cwd "$R" --issue x --default main > /dev/null 2>&1; assert_exit "usage" 2 $?

P4="$(awk '/^### Phase 4: /{f=1} /^### Phase 4\.5/{f=0} f' "$PLUGIN/skills/idd-all/SKILL.md")"
assert_grep "idd-all catches up in Phase 4" 'scripts/catch-up.sh" --cwd "$CWD" --issue "$N" --default "$DEFAULT_BRANCH"' "$P4"
print_summary "catch-up"
