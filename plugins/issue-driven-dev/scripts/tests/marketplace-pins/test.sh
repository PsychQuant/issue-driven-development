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
OTHER=$(jq -r '.plugins[] | (.source.ref == "\(.name)-v\(.version)" and (.source | has("sha") | not)) as $tag
      | ((.source | has("ref") | not) and (.source.sha // "" | test("^[0-9a-f]{40}$"))) as $commit
      | select(($tag or $commit) | not) | .name' "$REPO/.claude-plugin/marketplace.json"); RC=$?
assert_eq "each names the release tag of its version, or one full commit id" "0 " "$RC $OTHER"
assert_eq "CI asks GitHub about the real file, without the switch for file:// urls" "        run: python3 scripts/marketplace-pins.py check" \
  "$(grep -F 'scripts/marketplace-pins.py' "$REPO/.github/workflows/tests.yml")"

echo "── a repository with a release"
ORIGIN="file://$T/origin.git"; W="$T/work"; PLUGIN_JSON="$W/plugins/issue-driven-dev/.claude-plugin/plugin.json"
entry() { jq -cn --arg n "${3:-issue-driven-dev}" --arg v "$1" --argjson s "$2" '{name: $n, version: $v, source: $s}'; }   # <version> <source> [name]
entries() { mkdir -p "$W/.claude-plugin"; printf '%s\n' "$@" | jq -s '{plugins: .}' > "$W/.claude-plugin/marketplace.json"; }
version() { mkdir -p "$(dirname "$PLUGIN_JSON")"; printf '{"name": "issue-driven-dev", "version": "%s"}\n' "$1" > "$PLUGIN_JSON"; }
subdir() { printf '{"source": "git-subdir", "url": "%s", "path": "plugins/issue-driven-dev"%s}' "$ORIGIN" "$1"; }
tag() { subdir ", \"ref\": \"$1\""; }
sha() { subdir ", \"sha\": \"$1\""; }
pins() { OUT=$(python3 "$PINS" check --file-urls --repo-root "${1:-$W}" 2>&1); RC=$?; }
commit() { git -C "$W" add -A && git -C "$W" commit -qm "$1" && git -C "$W" rev-parse HEAD; }

git_fixture_init "$T/origin.git" --bare -b main && git_fixture_init "$W" -b main && git -C "$W" remote add origin "$ORIGIN"
version 1.0.0; entries "$(entry 1.0.0 "$(tag issue-driven-dev-v1.0.0)")"; FIRST=$(commit "release 1.0.0")
git -C "$W" tag issue-driven-dev-v1.0.0 && git -C "$W" push -q origin main issue-driven-dev-v1.0.0
RELEASED="ok${TAB}issue-driven-dev${TAB}1.0.0${TAB}issue-driven-dev-v1.0.0"
pins; assert_eq "the released version" "0 $RELEASED" "$RC $OUT"

# spectra-scenario: plugin-release-source / a pull request is merged before the next release / a merge after the release
version 2.0.0; SECOND=$(commit "set 2.0.0, without a tag")
echo more > "$W/plugins/issue-driven-dev/more.md"; THIRD=$(commit "a merged pull request"); git -C "$W" push -q origin main
pins; assert_eq "the entry still installs 1.0.0, though plugin.json on main has the next version" "0 $RELEASED" "$RC $OUT"

echo "── what the check answers"
# spectra-scenario: plugin-release-source / an entry does not install a released version / the answer for each source
MISSING=0123456789012345678901234567890123456789
git -C "$W" checkout -q -b a-pull-request; version 3.0.0; OPEN=$(commit "set 3.0.0 in an open pull request")
git -C "$W" tag issue-driven-dev-v3.0.0
git -C "$W" push -q origin a-pull-request issue-driven-dev-v3.0.0
git -C "$W" checkout -q -b merged-later "$FIRST"; echo x > "$W/plugins/issue-driven-dev/feature.md"; commit "a pull request from before 2.0.0" > /dev/null
git -C "$W" merge -q --no-edit "$SECOND"; UPDATED=$(git -C "$W" rev-parse HEAD)   # its first parent does not have 2.0.0
git -C "$W" checkout -q main; git -C "$W" merge -q --no-ff --no-edit merged-later; git -C "$W" push -q origin main
git -C "$W" tag issue-driven-dev-v2.0.0                          # here only, not pushed
git -C "$W" tag -a -m "an annotated tag" issue-driven-dev-v1.0.0-rc "$FIRST" && git -C "$W" push -q origin issue-driven-dev-v1.0.0-rc
OBJECT=$(git -C "$W" rev-parse issue-driven-dev-v1.0.0-rc)       # the id of the tag itself, which is no commit
git -C "$W" push -q origin main:refs/heads/issue-driven-dev-v9.0.0
row() { # <name> <version of the entry> <source> <exit code> <answer>
  entries "$(entry "$2" "$3")"; pins
  assert_eq "$1" "$4 ${5%%"$TAB"*}${TAB}issue-driven-dev${TAB}${5#*"$TAB"}" "$RC $OUT"
}
W1="wrong${TAB}"; NOT_TAG="the release tag of 1.0.0 is issue-driven-dev-v1.0.0"
IN_TAG="1.0.0 has the release tag issue-driven-dev-v1.0.0: name it as ref, not sha"; AWAY="is not in the history of the default branch of $ORIGIN"
row "the commit that set a version which has no tag" 2.0.0 "$(sha "$SECOND")" 0 "ok${TAB}2.0.0${TAB}$SECOND"
row "a later commit with the same version and other files" 2.0.0 "$(sha "$THIRD")" 1 \
  "$W1$THIRD is not the commit that set 2.0.0: the one before it has that version already"
row "a pull request that took the version in from the default branch, and was merged" 2.0.0 "$(sha "$UPDATED")" 1 \
  "$W1$UPDATED is not the commit that set 2.0.0: the one before it has that version already"
row "a commit of a version that has a tag" 1.0.0 "$(sha "$FIRST")" 1 "$W1$IN_TAG"
row "a commit of an open pull request" 3.0.1 "$(sha "$OPEN")" 1 "$W1$OPEN $AWAY"
row "a tag on a commit that the default branch does not have" 3.0.0 "$(tag issue-driven-dev-v3.0.0)" 1 "${W1}issue-driven-dev-v3.0.0 $AWAY"
row "the id of something that is not a commit" 2.0.0 "$(sha "$OBJECT")" 1 "$W1$OBJECT $AWAY"
row "a commit that the repository does not have" 2.0.0 "$(sha "$MISSING")" 1 "$W1$MISSING $AWAY"
row "a short commit id" 2.0.0 "$(sha "${SECOND:0:12}")" 1 "${W1}sha is not a full commit id"
row "a commit with another version" 2.0.1 "$(sha "$SECOND")" 1 "$W1$SECOND holds issue-driven-dev 2.0.0, the entry says issue-driven-dev 2.0.1"
row "a path" 1.0.0 '"./plugins/issue-driven-dev"' 1 "${W1}source is a path, so it installs the default branch"
row "another kind of source" 1.0.0 '{"source": "github", "repo": "a/b", "ref": "issue-driven-dev-v1.0.0"}' 1 "${W1}source is not a git-subdir"
row "no ref and no sha" 1.0.0 "$(subdir '')" 1 "${W1}source needs exactly one of ref and sha"
row "both" 1.0.0 "$(subdir ", \"ref\": \"issue-driven-dev-v1.0.0\", \"sha\": \"$FIRST\"")" 1 "${W1}source needs exactly one of ref and sha"
row "a sha of null, which Claude Code refuses" 1.0.0 "$(subdir ', "ref": "issue-driven-dev-v1.0.0", "sha": null')" 1 "${W1}source needs exactly one of ref and sha"
row "the default branch" 1.0.0 "$(tag main)" 1 "${W1}ref is main, $NOT_TAG"
row "the version was raised and the tag was not" 2.0.0 "$(tag issue-driven-dev-v1.0.0)" 1 \
  "${W1}ref is issue-driven-dev-v1.0.0, the release tag of 2.0.0 is issue-driven-dev-v2.0.0"
row "a tag that was not pushed" 2.0.0 "$(tag issue-driven-dev-v2.0.0)" 1 "${W1}the tag issue-driven-dev-v2.0.0 is not in $ORIGIN"
row "a branch with the name of a tag" 9.0.0 "$(tag issue-driven-dev-v9.0.0)" 1 "${W1}the tag issue-driven-dev-v9.0.0 is not in $ORIGIN"
git -C "$W" push -q origin main:refs/heads/issue-driven-dev-v1.0.0
row "a branch beside the tag of the same name" 1.0.0 "$(tag issue-driven-dev-v1.0.0)" 1 \
  "$W1$ORIGIN has a branch named issue-driven-dev-v1.0.0 beside the tag, and Claude Code installs the branch"
git -C "$W" push -q origin :refs/heads/issue-driven-dev-v1.0.0
row "a folder that is not there" 2.0.0 "$(sha "$SECOND" | sed 's|plugins/issue-driven-dev|plugins/other|')" 1 \
  "$W1$SECOND has no plugins/other/.claude-plugin/plugin.json"
row "another spelling of the folder" 1.0.0 "$(tag issue-driven-dev-v1.0.0 | sed 's|"plugins/issue-driven-dev"|"./plugins/issue-driven-dev/"|')" 0 "ok${TAB}1.0.0${TAB}issue-driven-dev-v1.0.0"
row "a path out of the repository" 2.0.0 "$(sha "$SECOND" | sed 's|plugins/issue-driven-dev|../other|')" 1 \
  "${W1}path is not a directory inside the repository"
for end in /. /./ /scripts/..; do   # Claude Code installs only the files directly in such a directory (#998)
  row "a path that ends in $end" 2.0.0 "$(sha "$SECOND" | sed "s|plugins/issue-driven-dev|&$end|")" 1 "${W1}path is not a directory inside the repository"
done
row "a url of another kind" 2.0.0 "$(sha "$SECOND" | sed 's|file://|git@|')" 1 "${W1}url is not an https url"
row "text that would act on a terminal is written out" $'1\n\e[2J' "$(tag main)" 1 \
  "${W1}ref is main, the release tag of 1\\u000a\\u001b[2J is issue-driven-dev-v1\\u000a\\u001b[2J"

entries "$(entry 1.0.0 "$(tag issue-driven-dev-v1.0.0)")"
OUT=$(python3 "$PINS" check --repo-root "$W" 2>&1); RC=$?
assert_eq "without the switch a file:// url is wrong too" "1 wrong${TAB}issue-driven-dev${TAB}url is not an https url" "$RC $OUT"
OUT=$(GIT_DIR="$T/nowhere" GIT_WORK_TREE="$T" python3 "$PINS" check --file-urls --repo-root "$W" 2>&1); RC=$?
assert_eq "it asks the same when a hook of git runs it" "0 $RELEASED" "$RC $OUT"
OUT=$(GIT_DEFAULT_HASH=sha256 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.bareRepository GIT_CONFIG_VALUE_0=explicit \
  python3 "$PINS" check --file-urls --repo-root "$W" 2>&1); RC=$?
assert_eq "… and whatever git is set to on this computer" "0 $RELEASED" "$RC $OUT"
mkdir "$T/a b"; OUT=$(TMPDIR="$T/a b" python3 "$PINS" check --file-urls --repo-root "$W" 2>&1); RC=$?
assert_eq "… and with a space in the path of the temporary folder" "0 $RELEASED" "$RC $OUT"
mkdir "$T/empty"; OUT=$(PATH="$T/empty" "$(command -v python3)" "$PINS" check --file-urls --repo-root "$W" 2>&1); RC=$?
assert_eq "without git nothing is known" "2 unknown${TAB}issue-driven-dev" "$RC $(printf '%s' "$OUT" | cut -f1,2)"

GOOD=$(entry 1.0.0 "$(tag issue-driven-dev-v1.0.0)"); NOWHERE=$(tag issue-driven-dev-v1.0.0 | sed 's|origin.git|nowhere.git|')
entries "$(entry 1.0.0 '"./p"' first)" "$(entry 1.0.0 "$NOWHERE")" "$GOOD"; pins
assert_eq "every entry gets its line, and a wrong one decides the exit code" \
  "1 wrong first"$'\n'"unknown issue-driven-dev"$'\n'"ok issue-driven-dev" "$RC $(printf '%s\n' "$OUT" | cut -f1,2 | tr '\t' ' ')"
entries "$(entry 1.0.0 "$NOWHERE")" "$GOOD"; pins
assert_eq "a repository that cannot be read says nothing about the entry" "2 unknown"$'\n'ok "$RC $(printf '%s\n' "$OUT" | cut -f1)"
git -C "$T/origin.git" tag -f -a -m "the release" issue-driven-dev-v1.0.0 "$FIRST" > /dev/null; entries "$GOOD"; pins
assert_eq "a release tag with a message of its own is the same release" "0 $RELEASED" "$RC $OUT"
OTHER_NAME=$(entry 2.0.0 "$(sha "$SECOND")" idd-route); entries "$OTHER_NAME"; pins
assert_eq "the plugin in that folder has another name" \
  "1 wrong${TAB}idd-route${TAB}$SECOND holds issue-driven-dev 2.0.0, the entry says idd-route 2.0.0" "$RC $OUT"
for bad in '{"plugins": []}' '{"plugins": [{"version": "1.0.0"}]}' '[]' 'not json' "$(printf '[%.0s' $(seq 200000))"; do
  printf '%s' "$bad" > "$W/.claude-plugin/marketplace.json"; pins
  assert_eq "no pass and no traceback for ${bad:0:40}" "2 1" "$RC $(printf '%s\n' "$OUT" | grep -c .)"
done
pins "$T"; assert_exit "nor for a missing file" 2 "$RC"

echo "── the commands of README"
# spectra-scenario: plugin-release-source / a version is released / the commit and its tag
BLOCK=$(awk '/^## 發布新版/{on=1; next} on && /^## /{exit} on && /^```bash/{code=1; next} code && /^```/{exit} code' "$REPO/README.md")
V=$(printf '%s\n' "$BLOCK" | sed -n 's/^P=issue-driven-dev V=\([0-9.]*\)$/\1/p')
require "README has the commands of a release, with a version" test -n "$V"
release() { (cd "$W" && bash -c "$BLOCK"); }   # a cd that fails must not run them in the repository of the caller
git -C "$W" checkout -q -- . && version "$V"; entries "$(entry "$V" "$(tag "issue-driven-dev-v$V")")"; commit "release $V" > /dev/null
git -C "$T" clone -q "$ORIGIN" other && git -C "$T/other" tag "issue-driven-dev-v$V" && git -C "$T/other" push -q origin "issue-driven-dev-v$V"
BEFORE=$(git -C "$T/origin.git" rev-parse main)
release > "$T/refused.log" 2>&1; RC=$?
assert_eq "when the tag is refused, main does not move either" "$BEFORE" "$(git -C "$T/origin.git" rev-parse main)"
refute "… and the commands fail" test "$RC" = 0
git -C "$T/origin.git" tag -d "issue-driven-dev-v$V" > /dev/null
refute "a local tag that a failed push left behind is not pushed again" release
assert_eq "… so main has still not moved" "$BEFORE" "$(git -C "$T/origin.git" rev-parse main)"
git -C "$W" tag -d "issue-driven-dev-v$V" > /dev/null
require "without it both are pushed" release
assert_eq "the tag is the commit of the release, which main has" "$(git -C "$W" rev-parse HEAD) $(git -C "$W" rev-parse HEAD)" \
  "$(git -C "$T/origin.git" rev-parse "issue-driven-dev-v$V^{commit}") $(git -C "$T/origin.git" rev-parse main)"
pins; assert_eq "… and the entry installs it" "0 ok${TAB}issue-driven-dev${TAB}$V${TAB}issue-driven-dev-v$V" "$RC $OUT"
print_summary marketplace-pins
