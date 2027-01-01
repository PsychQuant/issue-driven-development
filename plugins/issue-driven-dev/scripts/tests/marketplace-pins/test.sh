#!/usr/bin/env bash
# Test: the plugins of marketplace.json install released versions, and scripts/marketplace-pins.py says when not (#998).
#
# Offline: the repositories are made here and read by file:// urls. The job `marketplace-pins` of tests.yml runs the same
# program on the real marketplace.json, against GitHub; here only the form of the real file is looked at.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"; REPO="$(cd "$PLUGIN/../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
T=$(git_fixture_mktemp) || exit 1
PINS="$REPO/scripts/marketplace-pins.py"; TAB=$'\t'

echo "── the real marketplace.json"
# spectra-scenario: plugin-release-source / a pull request is merged before the next release / the plugins of this repository
URL=https://github.com/PsychQuant/issue-driven-development.git
assert_eq "both plugins come from a directory of this repository" \
  "issue-driven-dev git-subdir $URL plugins/issue-driven-dev"$'\n'"idd-route git-subdir $URL plugins/idd-route" \
  "$(jq -r '.plugins[] | "\(.name) \(.source.source) \(.source.url) \(.source.path)"' "$REPO/.claude-plugin/marketplace.json")"
assert_eq "each names the release tag of its version, or one full commit id" "" \
  "$(jq -r '.plugins[] | (.source.ref == "\(.name)-v\(.version)" and .source.sha == null) as $tag
      | (.source.ref == null and (.source.sha // "" | test("^[0-9a-f]{40}$"))) as $commit
      | select(($tag or $commit) | not) | .name' "$REPO/.claude-plugin/marketplace.json")"
assert_output_grep "CI asks GitHub about the real file" "run: python3 scripts/marketplace-pins.py check" "$REPO/.github/workflows/tests.yml"

echo "── a repository with a release"
ORIGIN="file://$T/origin.git"; W="$T/work"
write() { # <version in plugin.json> <source of the entry> [version of the entry] → both files of $W
  mkdir -p "$W/.claude-plugin" "$W/plugins/issue-driven-dev/.claude-plugin"
  printf '{"name": "issue-driven-dev", "version": "%s"}\n' "$1" > "$W/plugins/issue-driven-dev/.claude-plugin/plugin.json"
  jq -n --arg v "${3:-$1}" --argjson s "$2" '{plugins: [{name: "issue-driven-dev", version: $v, source: $s}]}' > "$W/.claude-plugin/marketplace.json"
}
subdir() { printf '{"source": "git-subdir", "url": "%s", "path": "plugins/issue-driven-dev"%s}' "$ORIGIN" "$1"; }
pins() { OUT=$(python3 "$PINS" check --repo-root "${1:-$W}" 2>&1); RC=$?; }
commit() { git -C "$W" add -A && git -C "$W" commit -qm "$1"; }

git_fixture_init "$T/origin.git" --bare -b main && git_fixture_init "$W" -b main && git -C "$W" remote add origin "$ORIGIN"
write 1.0.0 "$(subdir ', "ref": "issue-driven-dev-v1.0.0"')"; commit "release 1.0.0"
git -C "$W" tag issue-driven-dev-v1.0.0 && git -C "$W" push -q origin main issue-driven-dev-v1.0.0
FIRST=$(git -C "$W" rev-parse HEAD)
pins; assert_eq "the released version" "0 ok${TAB}issue-driven-dev${TAB}1.0.0${TAB}issue-driven-dev-v1.0.0" "$RC $OUT"

# spectra-scenario: plugin-release-source / a pull request is merged before the next release / a merge after the release
echo more > "$W/plugins/issue-driven-dev/more.md"; write 2.0.0 "$(subdir ', "ref": "issue-driven-dev-v1.0.0"')" 1.0.0
commit "a merged pull request"; git -C "$W" push -q origin main
pins; assert_eq "the entry still installs 1.0.0, though plugin.json on main has the next version" \
  "0 ok${TAB}issue-driven-dev${TAB}1.0.0${TAB}issue-driven-dev-v1.0.0" "$RC $OUT"

echo "── what the check answers"
# spectra-scenario: plugin-release-source / an entry does not install a released version / the answer for each source
SECOND=$(git -C "$W" rev-parse HEAD); MISSING=0123456789012345678901234567890123456789
git -C "$W" branch -q issue-driven-dev-v9.0.0 && git -C "$W" push -q origin issue-driven-dev-v9.0.0
row() { # <name> <version of the entry> <source> <exit code> <answer>
  write 2.0.0 "$3" "$2"; pins
  assert_eq "$1" "$4 $5" "$RC $(printf '%s' "$OUT" | cut -f1,3-)"
}
NOT_TAG="the release tag of 1.0.0 is issue-driven-dev-v1.0.0"
row "a commit of a version without a tag" 1.0.0 "$(subdir ", \"sha\": \"$FIRST\"")" 0 "ok${TAB}1.0.0${TAB}$FIRST"
row "a path" 1.0.0 '"./plugins/issue-driven-dev"' 1 "wrong${TAB}source is a path, so it installs the default branch"
row "another kind of source" 1.0.0 '{"source": "github", "repo": "a/b", "ref": "issue-driven-dev-v1.0.0"}' 1 "wrong${TAB}source is not a git-subdir"
row "no ref and no sha" 1.0.0 "$(subdir '')" 1 "wrong${TAB}source needs exactly one of ref and sha"
row "both" 1.0.0 "$(subdir ", \"ref\": \"issue-driven-dev-v1.0.0\", \"sha\": \"$FIRST\"")" 1 "wrong${TAB}source needs exactly one of ref and sha"
row "the default branch" 1.0.0 "$(subdir ', "ref": "main"')" 1 "wrong${TAB}ref is main, $NOT_TAG"
row "the version was raised and the tag was not" 2.0.0 "$(subdir ', "ref": "issue-driven-dev-v1.0.0"')" 1 \
  "wrong${TAB}ref is issue-driven-dev-v1.0.0, the release tag of 2.0.0 is issue-driven-dev-v2.0.0"
row "a tag that was not pushed" 2.0.0 "$(subdir ', "ref": "issue-driven-dev-v2.0.0"')" 1 "wrong${TAB}the tag issue-driven-dev-v2.0.0 is not in $ORIGIN"
row "a branch with the name of a tag" 9.0.0 "$(subdir ', "ref": "issue-driven-dev-v9.0.0"')" 1 "wrong${TAB}the tag issue-driven-dev-v9.0.0 is not in $ORIGIN"
row "a short commit id" 1.0.0 "$(subdir ", \"sha\": \"${FIRST:0:12}\"")" 1 "wrong${TAB}sha is not a full commit id"
row "a commit that the repository does not have" 1.0.0 "$(subdir ", \"sha\": \"$MISSING\"")" 1 "wrong${TAB}the commit $MISSING is not in $ORIGIN"
row "a commit with another version" 1.0.0 "$(subdir ", \"sha\": \"$SECOND\"")" 1 "wrong${TAB}$SECOND holds issue-driven-dev 2.0.0, the entry says 1.0.0"
row "a folder that is not there" 1.0.0 "$(subdir ", \"sha\": \"$FIRST\"" | sed 's|plugins/issue-driven-dev|plugins/other|')" 1 \
  "wrong${TAB}$FIRST has no plugins/other/.claude-plugin/plugin.json"
row "a path out of the repository" 1.0.0 "$(subdir ", \"sha\": \"$FIRST\"" | sed 's|plugins/issue-driven-dev|../other|')" 1 \
  "wrong${TAB}path is not a directory inside the repository"
row "a url of another kind" 1.0.0 "$(subdir ", \"sha\": \"$FIRST\"" | sed 's|file://|git@|')" 1 "wrong${TAB}url is not an https url"
write 1.0.0 "$(subdir ", \"sha\": \"$FIRST\"" | sed 's|origin.git|nowhere.git|')"; pins
assert_eq "a repository that cannot be read says nothing about the entry" "2 unknown" "$RC $(printf '%s' "$OUT" | cut -f1)"
echo '{"plugins": []}' > "$W/.claude-plugin/marketplace.json"; pins
assert_exit "a file without plugins is not a pass" 2 "$RC"
pins "$T"; assert_exit "nor is a missing file" 2 "$RC"

echo "── the commands of README"
# spectra-scenario: plugin-release-source / a version is released / the commit and its tag
BLOCK=$(awk '/^## 發布新版/{on=1; next} on && /^## /{exit} on && /^```bash/{code=1; next} code && /^```/{exit} code' "$REPO/README.md")
V=$(printf '%s\n' "$BLOCK" | sed -n 's/^V=\([0-9.]*\).*/\1/p')
require "README has the commands of a release, with a version" test -n "$V"
git -C "$W" checkout -q -- . && write "$V" "$(subdir ", \"ref\": \"issue-driven-dev-v$V\"")"; commit "release $V"
git -C "$T" clone -q "$ORIGIN" other && git -C "$T/other" tag "issue-driven-dev-v$V" && git -C "$T/other" push -q origin "issue-driven-dev-v$V"
BEFORE=$(git -C "$T/origin.git" rev-parse main)
(cd "$W" && bash -c "$BLOCK") > "$T/refused.log" 2>&1; RC=$?
assert_eq "when the tag is refused, main does not move either" "$BEFORE" "$(git -C "$T/origin.git" rev-parse main)"
refute "… and the commands fail" test "$RC" = 0
git -C "$T/origin.git" tag -d "issue-driven-dev-v$V" > /dev/null; git -C "$W" tag -d "issue-driven-dev-v$V" > /dev/null
require "otherwise both are pushed" bash -c "cd '$W' && $BLOCK"
assert_eq "the tag is the commit of the release, which main has" "$(git -C "$W" rev-parse HEAD) $(git -C "$W" rev-parse HEAD)" \
  "$(git -C "$T/origin.git" rev-parse "issue-driven-dev-v$V^{commit}") $(git -C "$T/origin.git" rev-parse main)"
pins; assert_eq "… and the entry installs it" "0 ok${TAB}issue-driven-dev${TAB}$V${TAB}issue-driven-dev-v$V" "$RC $OUT"
print_summary marketplace-pins
