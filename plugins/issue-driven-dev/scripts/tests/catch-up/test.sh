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

# spectra-scenario: idd-pr-hitl-modes / the default branch was released during the run / an entry of the changelog after the merge
# #897: a release turns [Unreleased] into a version while the branch is open; git merges the entry below that version without a conflict
note() { printf '%s\n' "$OUT" | sed -n 's/^→ Changelog: //p'; }
START='# Changelog\n\n## [Unreleased]\n\n### Fixed\n\n- old fix\n\n## [0.2.0] - 2026-01-01\n\n- frist release\n'
RELEASED='# Changelog\n\n## [Unreleased]\n\n## [0.3.0] - 2026-02-02\n\n### Fixed\n\n- old fix\n\n## [0.2.0] - 2026-01-01\n\n- frist release\n'
logcase() { # file, sed program the branch runs on it, what lands: release|other → up
  SEQ=$((SEQ + 1)); O="$W/o$SEQ.git"; R="$W/r$SEQ"; local d="$W/other$SEQ"
  git_fixture_init "$O" --bare -b main; git_fixture_init "$R" -b main
  git -C "$R" config user.email d@example.test; git -C "$R" config user.name D; git -C "$R" remote add origin "$O"
  mkdir -p "$R/$(dirname "$1")"; printf "$START" > "$R/$1"; git -C "$R" add .; git -C "$R" commit -qm a; git -C "$R" push -q origin main
  git -C "$R" checkout -q -b idd/7-x; echo w > "$R/w"; awk "$2" "$R/$1" > "$W/log" && cp "$W/log" "$R/$1"; git -C "$R" add .; git -C "$R" commit -qm "w (#7)"
  git clone -q "$O" "$d"; git -C "$d" config user.email o@example.test; git -C "$d" config user.name O
  if [ "$3" = release ]; then printf "$RELEASED" > "$d/$1"; else echo z > "$d/z"; fi
  git -C "$d" add .; git -C "$d" commit -qm other; git -C "$d" push -q origin main; up; }
ENTRY='{print} /^- old fix/{print "- new fix (#7)"}'
logcase CHANGELOG.md "$ENTRY" release
assert_eq "a release landed: merged without a conflict, and the entry is below the released version" "0|merged|10" "$RC|$(word)|$(grep -n '^- new fix' "$R/CHANGELOG.md" | cut -d: -f1)"
assert_grep "… which one line says, with the place" "CHANGELOG.md line 10 is below [0.3.0]" "$(note)"
assert_eq "… one line, after the one of the merge" "2|→ Catch up" "$(printf '%s\n' "$OUT" | grep -c .)|$(printf '%s\n' "$OUT" | head -1 | cut -d: -f1)"
assert_eq "… and the file is left as git merged it" "" "$(git -C "$R" status --porcelain)"
logcase pkg/CHANGELOG.md "$ENTRY" release;  assert_grep "a changelog in a folder is named with its path" "pkg/CHANGELOG.md line 10 is below [0.3.0]" "$(note)"
logcase CHANGELOG.md '{print} /^- old fix/{print ""; print "- new fix (#7)"; print "  second line"}' release
assert_grep "the line named is the first one with text" "line 11 is below [0.3.0]" "$(note)"
# a setting of the user that joins hunks: a corrected line above the entry is not the entry
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=diff.interHunkContext GIT_CONFIG_VALUE_0=20
logcase CHANGELOG.md '/^- old fix/{print "- old fix, corrected"; next} {print} /^- frist/{print "- new fix (#7)"}' release
assert_grep "with diff.interHunkContext set: the line named is the one of the entry" "line 14 is below [0.2.0]" "$(note)"
unset GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0
# a corrected line with the entry directly below it, or above it, is one hunk: git does not say which line is which
logcase CHANGELOG.md '/^- old fix/{print "- old fix, corrected"; print "- new fix (#7)"; next} {print}' release
assert_grep "an entry directly below a corrected one: the lines of both are named" "CHANGELOG.md lines 9-10 are below [0.3.0]" "$(note)"
assert_grep "… and it says that a line of a range can be a correction" "a range can also hold text this branch only corrected" "$(note)"
logcase CHANGELOG.md '/^- old fix/{print "- new fix (#7)"; print "- old fix, corrected"; next} {print}' release
assert_grep "… directly above it: the same" "lines 9-10 are below [0.3.0]" "$(note)"
# a correction that became longer above the entry: the entry is named too
logcase CHANGELOG.md '/^- old fix/{print "- old fix,"; print "  corrected"; next} {print} /^- frist/{print ""; print "- new fix (#7)"}' release
assert_grep "each place is named" "lines 9-10 are below [0.3.0], line 16 is below [0.2.0]" "$(note)"; assert_eq "… in one line" 1 "$(note | grep -c .)"
while IFS='|' read -r name prog lands; do
  logcase CHANGELOG.md "$prog" "$lands"; assert_eq "$name: merged, no line about the changelog" "0|merged|" "$RC|$(word)|$(note)"
done <<'ROWS'
no release landed, the entry is below [Unreleased]|{print} /^- old fix/{print "- new fix (#7)"}|other
the branch did not touch the changelog|{print}|release
the branch corrected a word of a released version|{sub(/frist/, "first"); print}|other
the branch is the release itself|{print} /^## .Unreleased/{print ""; print "## [0.9.0] - 2026-03-03"}|other
ROWS
new; lands z; up; assert_eq "a repository without a changelog: one line, as before" "1|merged" "$(printf '%s\n' "$OUT" | grep -c .)|$(word)"

P4="$(awk '/^### Phase 4: /{f=1} /^### Phase 4\.5/{f=0} f' "$PLUGIN/skills/idd-all/SKILL.md")"
assert_grep "idd-all catches up in Phase 4" 'scripts/catch-up.sh" --cwd "$CWD" --issue "$N" --default "$DEFAULT_BRANCH"' "$P4"
assert_grep "idd-all moves a misplaced changelog entry before the gate and the round (#897)" '→ Changelog:' "$P4"
print_summary "catch-up"
