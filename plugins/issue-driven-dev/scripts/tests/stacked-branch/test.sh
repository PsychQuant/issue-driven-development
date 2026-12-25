#!/usr/bin/env bash
# stacked-branch — the next issue starts from the branch of a verified pull request that cannot be merged yet (#907).
# The commands of references/pr-flow.md, cut out of the text and run in order. Real git, a local bare origin.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
W=$(git_fixture_mktemp) || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
FLOW="$PLUGIN/references/pr-flow.md"; ALL="$PLUGIN/skills/idd-all/SKILL.md"
awk '/^### The next issue needs a pull request that cannot be merged yet/{f=1; next} f && /^##/{exit} f' "$FLOW" > "$W/section"
part() { awk -v k="$1" '/^ *```bash$/{n++; f=1; next} f && /^ *```$/{f=0} f && n==k' "$W/section"; }
fill() { sed -e "s|<M>-<slug>|5-first|g; s|<N>-<slug>|7-second|g; s|<default>|main|g; s|<START>|${START:-}|g"; }
assert_eq "the section has two blocks of commands" 2 "$(grep -cE '^ *```bash$' "$W/section")"

# spectra-scenario: idd-pr-hitl-modes / the next issue depends on a pull request that waits / the commands of the section, in order
R="$W/r"; O="$W/o.git"; git_fixture_init "$O" --bare -b main; git_fixture_init "$R" -b main; cd "$R" || exit 1
git remote add origin "$O"; echo a > a; git add a; git commit -qm a; git push -q origin main
save() { echo "$2" >> "$1"; git add "$1"; git commit -qm "$3"; }
subjects() { git log --reverse --format=%s origin/main..HEAD | tr '\n' ';'; }
files() { git diff --name-only origin/main...HEAD | tr '\n' ' '; }
git checkout -q -b idd/5-first; save first one "fix: first (#5)"; git push -q origin idd/5-first; TIP5=$(git rev-parse HEAD)
OUT=$(eval "$(part 1 | fill)" 2>&1); RC=$?
git checkout -q idd/7-second 2>/dev/null
assert_eq "block 1: the branch of the next issue starts at the branch of the first one" "0 $TIP5" "$RC $(git rev-parse idd/7-second 2>&1)"
START=$(printf '%s\n' "$OUT" | sed -n 's/^start: //p'); assert_eq "… and the commit it starts at is printed" "$TIP5" "$START"
save second one "fix: second (#7)"; save second two "test: second (#7)"
# the first pull request gets one more commit, is merged as one commit, and another one lands
git checkout -q idd/5-first; save first two "fix: the review of first (#5)"
git checkout -q main; git merge -q --squash idd/5-first > /dev/null; git commit -qm "first (#5) (#90)"; save other x "other (#91)"; git push -q origin main
git checkout -q idd/7-second; git fetch -q origin
assert_eq "before the rebase the range of the next issue still holds the first one" "fix: first (#5);fix: second (#7);test: second (#7); first second " "$(subjects) $(files)"
OUT=$(eval "$(part 2 | fill)" 2>&1); RC=$?
assert_eq "block 2: only the commits of the next issue are left, on top of the default branch" \
  "0 idd/7-second fix: second (#7);test: second (#7); second " "$RC $(git branch --show-current) $(subjects) $(files)"
assert_eq "… with what was merged below them" "one two x" "$(cat first other | tr '\n' ' ' | sed 's/ $//')"
assert_eq "… and the block prints them for a look" 2 "$(printf '%s\n' "$OUT" | grep -c '(#7)$')"
assert_eq "nothing of the next issue was pushed on the way" "" "$(git ls-remote "$O" 'refs/heads/idd/7-*')"

SECTION=$(tr '\n' ' ' < "$W/section" | tr -s ' ')
assert_grep "the section says what waits for the rebase" 'Before the rebase, no verify, no push, no pull request and no `/idd-all #N`' "$SECTION"
assert_grep "… and that a cloud session cannot do this" "Not in a Claude Code cloud session" "$SECTION"
assert_output_grep "idd-all points at the section" 'pr-flow.md#the-next-issue-needs-a-pull-request-that-cannot-be-merged-yet-907' "$ALL"
print_summary "stacked-branch"
