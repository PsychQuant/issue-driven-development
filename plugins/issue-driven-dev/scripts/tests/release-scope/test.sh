#!/usr/bin/env bash
# Test: scripts/release-scope.py — what the next release of a plugin holds, and the check of an installed one (#1004).
#
# The fixture is a marketplace repository with a bare `origin`, and a stand-in for `gh` that answers from files. Each
# Example of the capability idd-release that the program decides runs here; what the skill says is checked at the end.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

SCRIPT="$PLUGIN/scripts/release-scope.py"
W="$(git_fixture_mktemp)" || exit 1
R="$W/shop"
GHFIX="$W/gh"
mkdir "$GHFIX"

# ── the stand-ins ───────────────────────────────────────────────────────────
cat > "$W/gh-stub" <<'STUB'
#!/usr/bin/env bash
case " $* " in *" --hostname github.com "*) ;; *) echo "gh: asked the host of the user" >&2; exit 1 ;; esac
for a in "$@"; do case "$a" in repos/*) p="$a" ;; esac; done
f="$GHFIX/$(printf '%s' "$p" | tr '/?&=' '____')"
if [ -f "$f" ]; then cat "$f"; else echo "gh: Not Found (HTTP 404)" >&2; exit 1; fi
STUB
cat > "$W/claude-stub" <<'STUB'
#!/usr/bin/env bash
# claude plugin marketplace add SOURCE · claude plugin install NAME@MARKET · claude plugin list --json
case "$CLAUDE_CONFIG_DIR${CLAUDE_CODE_PLUGIN_CACHE_DIR-}" in ''|"$HOME/.claude"|*/of-the-user) echo "the configuration of the user was used" >&2; exit 9 ;; esac
[ "$2" = list ] || echo "Working…"      # the progress is on stdout, the reason of a failure on stderr
mkdir -p "$CLAUDE_CONFIG_DIR/plugins"; cd "$CLAUDE_CONFIG_DIR/plugins" || exit 9
case "$2" in
  marketplace) [ "$4" = acme/shop ] || { echo "no marketplace at $4" >&2; exit 1; }
               echo '{"shop-market": {}}' > known_marketplaces.json ;;
  install) [ "$3" = alpha@shop-market ] || { echo "Plugin $3 not found" >&2; exit 1; }
           mkdir -p here/.claude-plugin; printf '{"name": "alpha", "dependencies": [%s]}' "${NEEDS:-}" > here/.claude-plugin/plugin.json
           printf '{"plugins": {"there@shop-market": [], "%s": [{"version": "1.3.0", "gitCommitSha": "%s", "installPath": "%s"}]}}' "$3" "$INSTALLED" "$PWD/here" > installed_plugins.json
           [ -z "${WARN:-}" ] || echo "⚠ Warning: $WARN" ;;
  list) all='[{"id": "alpha@shop-market", "errors": ['"${BROKEN:-}"']}]'; printf '%s' "${LIST:-$all}" ;;
esac
STUB
chmod +x "$W/gh-stub" "$W/claude-stub"
file_of() { printf '%s/%s' "$GHFIX" "$(printf 'repos/acme/shop%s' "$1" | tr '/?&=' '____')"; }
put() { printf '%s' "$2" > "$(file_of "$1")"; }                                         # path below the repository, the answer
issue() { put "/issues/$1" "{\"title\": \"$3\", \"state\": \"$2\"}"; }                 # number state title
pull() { put "/issues/$1" "{\"title\": \"$2\", \"state\": \"closed\", \"body\": \"$3\", \"pull_request\": {\"merged_at\": \"2026-01-01T00:00:00Z\"}}"; }
runs_path() { printf '/commits/%s/check-runs?per_page=100&page=1' "$(git -C "$R" rev-parse HEAD)"; }
checks() { # the check runs, as JSON — for the commit that is the tip of main now
  put "$(runs_path)" "{\"check_runs\": [$1]}"
  put "/commits/$(git -C "$R" rev-parse HEAD)/status?per_page=100" '{"statuses": []}'
}
GREEN='{"name": "suites", "status": "completed", "conclusion": "success"}'

run() { OUT=$(GHFIX="$GHFIX" IDD_GH_BIN="$W/gh-stub" python3 -I "$SCRIPT" check --repo-root "$R" --repo acme/shop "$@" 2>"$W/err"); RC=$?; }
of() { printf '%s\n' "$OUT" | awk -F'\t' -v k="$1" '$1 == k' | cut -f2- | tr '\t' '|'; }   # the rows of one word, without it

g() { git -C "$R" "$@"; }
manifest() { mkdir -p "$R/$1/.claude-plugin"; printf '{"name": "%s", "version": "%s"}\n' "$(basename "$1")" "$2" > "$R/$1/.claude-plugin/plugin.json"; }
skill() { mkdir -p "$R/$1"; printf -- '---\nname: %s\n%s---\ntext\n' "$(basename "$1")" "${2:-}" > "$R/$1/SKILL.md"; }   # folder, frontmatter lines
commit() { g add -A; g commit -q -m "$1"; }
push() { g push -q --force origin main; checks "$GREEN"; g update-ref refs/remotes/origin/main "$BASE"; }   # as if another clone pushed
direct() { put "/commits/$(g rev-parse "${1:-HEAD}")/pulls" '[]'; }   # no pull request brought this commit
merged() { # number [commit] [merge commit of the pull request] — a pull request brought this commit
  local c; c=$(g rev-parse "${2:-HEAD}")
  put "/commits/$c/pulls" "[{\"number\": $1, \"merged_at\": \"2026-01-01T00:00:00Z\", \"merge_commit_sha\": \"$(g rev-parse "${3:-$c}")\"}]"
}
entry() { printf '{"name": "%s", "version": "%s", "source": %s}' "$1" "$2" "$3"; }
subdir() { printf '{"source": "git-subdir", "url": "https://github.com/%s.git", "path": "%s", %s}' "$1" "$2" "$3"; }
market() { mkdir -p "$R/.claude-plugin"; printf '{"name": "shop-market", "plugins": [%s]}\n' "$1" > "$R/.claude-plugin/marketplace.json"; }
note() { # the text that goes below the first [Unreleased]
  python3 - "$R/plugins/alpha/CHANGELOG.md" "$1" <<'PY'
import sys
p, text = sys.argv[1:]; s = open(p).read()
open(p, "w").write(s.replace("## [Unreleased]\n", "## [Unreleased]\n\n" + text + "\n", 1))
PY
}

# ── a repository with one release of alpha, and what was merged after it ────
git_fixture_init "$W/o.git" --bare -b main
git_fixture_init "$R" -b main; g remote add origin "$W/o.git"
manifest plugins/alpha 1.2.0; manifest plugins/beta 0.4.0; manifest plugins/gamma 2.0.0
skill plugins/alpha/skills/one 'argument-hint: "[--fast] [--old]"
'
skill plugins/alpha/skills/two; mkdir -p "$R/plugins/alpha/agents"; echo x > "$R/plugins/alpha/agents/helper.md"
mkdir "$R/plugins/alpha/commands"; echo go > "$R/plugins/alpha/commands/go.md"; echo '{"mcpServers": {"srv": {}}}' > "$R/plugins/alpha/.mcp.json"
skill plugins/beta/skills/b
printf '# Changelog\n\n## [Unreleased]\n\n## [1.2.0] - 2026-01-01\n\n### Fixed\n\n- A thing (#1)\n\n## [Unreleased]\n\n- **BREAKING** of long ago (#2)\n' > "$R/plugins/alpha/CHANGELOG.md"
printf '# Shop\n\n## Release notes\n\n## 發布新版\n\n```\n## Publishing in a fence\n```\n' > "$R/README.md"
ALPHA=$(entry alpha 1.2.0 "$(subdir acme/shop plugins/alpha '"ref": "alpha-v1.2.0"')")
FAR=$(entry far 9.9.9 "$(subdir other/repo plugins/alpha '"ref": "far-v9.9.9"')")
market "$ALPHA, $(entry beta 0.4.0 '"./plugins/beta"'), $(entry gamma 2.0.0 '"./plugins/gamma"'), $FAR"
commit "release"; BASE=$(g rev-parse HEAD); BASE12=$(g rev-parse --short=12 HEAD); g tag -a -m r alpha-v1.2.0
g push -q origin main alpha-v1.2.0
put "" '{"full_name": "acme/shop"}'
START() { g checkout -q --force -B main "$BASE"; }

# spectra-scenario: idd-release / A person asks what the next version holds / the rows of one plugin
skill plugins/alpha/skills/three
note '### Added

- Skill three (#5)'
sed 's/^- A thing (#1)$/- A thing (#1)\
- Came too late (#7)/' "$R/plugins/alpha/CHANGELOG.md" > "$W/changelog" && cp "$W/changelog" "$R/plugins/alpha/CHANGELOG.md"
commit "Add three (#10)"; merged 10
g checkout -q -b topic; echo y > "$R/plugins/alpha/skills/one/more.md"; commit "fix: a thing (#6)"
g checkout -q main; g merge -q --no-ff -m "Merge pull request #11 from acme/topic" topic
skill plugins/alpha/skills/two 'user-invocable: false
'
commit "tidy the menu"; C12=$(g rev-parse HEAD)
echo z > "$R/plugins/beta/notes.md"; commit "beta only (#8)"
push; HEAD12=$(g rev-parse --short=12 HEAD)
issue 5 open "Three"; issue 6 closed 'A\ttab'; issue 8 closed "Beta"
pull 10 "Add the skill three" "Refs #5"; pull 11 "Fix a thing" ""; pull 12 "Tidy the menu" "no number here"
merged 12 "$C12"; direct
run --plugin alpha
assert_exit "one plugin: everything was read" 0 "$RC"
assert_eq "one plugin: every row" "steps	README.md:5	發布新版
ci	passed	1
plugin	alpha	plugins/alpha
published	1.2.0	$BASE12	tag alpha-v1.2.0 of marketplace.json
branch	main	$HEAD12	1.2.0
change	PR #12	Tidy the menu	skills	names no issue
change	PR #11	Fix a thing	skills	#6
change	PR #10	Add the skill three	CHANGELOG.md, skills	#5
issue	#5	open	changelog: pending	Three
issue	#6	closed	changelog: no	A\\u0009tab
breaks	can no longer be typed: /two
new	skill or command: /three
suggest	major	2.0.0	can no longer be typed: /two
problem	no-changelog	no entry under a version that is not released yet names #6
problem	no-changelog	these changes name no issue, and no entry names their pull request: PR #12
problem	late	[1.2.0] was released before it got this entry: Came too late (#7)
problem	open	merged, and the issue is still open: #5
problem	unmarked	something stops working for users, and no entry that is not released yet says BREAKING
other	beta	0.4.0	1
other	gamma	2.0.0	0" "$OUT"
assert_eq "one plugin: the working tree was not changed" "" "$(g status --porcelain)"

run
assert_eq "no plugin named: each plugin that changed is checked" "alpha|plugins/alpha
beta|plugins/beta" "$(of plugin)"
assert_eq "no plugin named: … and the others have nothing" "gamma" "$(of nothing)"
assert_eq "a plugin without a tag: the commit that set its version" \
  "0.4.0|$BASE12|the commit that set the version, there is no tag" "$(of published | tail -1)"
refute_grep "an entry that installs another repository is not one of this one" "far" "$OUT"

# The branch of origin counts, not the working tree
g checkout -q -b elsewhere "$BASE"; echo changed > "$R/plugins/alpha/skills/one/SKILL.md"; run --plugin alpha
assert_eq "a checkout of another branch with a changed file: the same answer" "major|2.0.0|can no longer be typed: /two" "$(of suggest)"

# ── the number ──────────────────────────────────────────────────────────────
# spectra-scenario: idd-release / The lowest version number that fits / what raises the number
number() { # label, expected "size|version", commit message — the changes stand in the working tree
  commit "$3"; push; direct; run --plugin alpha
  assert_eq "number: $1" "$2" "$(of suggest | cut -d'|' -f1,2)"; START
}
START; echo f > "$R/plugins/alpha/fix.sh"; note '### Fixed

- A fix (#6)'; number "a fix" "patch|1.2.1" "a fix (#6)"
assert_eq "number: an old entry that says BREAKING is no reason" "" "$(of marked)"
skill plugins/alpha/skills/four; number "a new skill" "minor|1.3.0" "x (#6)"
skill plugins/alpha/skills/one 'argument-hint: "[--fast] [--old] [--new]"
'; number "a new option" "minor|1.3.0" "x (#6)"
note '### Added

- Something (#6)'; number "an entry under Added" "minor|1.3.0" "x (#6)"
note '### Added

### Fixed

- Something (#6)'; number "a heading Added with nothing below it" "patch|1.2.1" "x (#6)"
note '### Added

#### Skill one

- Something (#6)'; number "an entry under a deeper heading below Added" "minor|1.3.0" "x (#6)"
g rm -q -r plugins/alpha/skills/one; number "a skill is gone" "major|2.0.0" "x (#6)"
for n in 1 2 3 4 5 6 7 8 9; do skill "plugins/alpha/skills/a-skill-with-quite-a-long-name-$n"; done; number "many new skills" "minor|1.3.0" "x (#6)"
assert_grep "number: … and each of them is named" "/a-skill-with-quite-a-long-name-9" "$(of new)"
g rm -q plugins/alpha/agents/helper.md; number "an agent is gone" "major|2.0.0" "x (#6)"
g rm -q plugins/alpha/commands/go.md; number "a command is gone" "major|2.0.0" "x (#6)"
echo '{}' > "$R/plugins/alpha/.mcp.json"; number "an MCP server is gone" "major|2.0.0" "x (#6)"
skill plugins/alpha/skills/two 'user-invocable: false
'; number "a skill can no longer be typed" "major|2.0.0" "x (#6)"
skill plugins/alpha/skills/two 'user-invocable: false   # only for other skills
'; note '- Says so when a BREAKING mark is missing (#6)'; number "… with a comment behind the value" "major|2.0.0" "x (#6)"
assert_eq "number: a sentence about the word BREAKING marks nothing" "1 " "$(of problem | grep -c unmarked) $(of marked)"
note '### Breaking

### Changed

- Breaking a long line in two works (#6)
- One line that **breaking** is in, and (breaking a rule) (#6)
- `breaking` is a word of the configuration, `**BREAKING**: x` and `BREAKING CHANGE: x` too (#6)
- No BREAKING CHANGE: fine (#6)
- No breaking changes (#6)'; number "an empty heading Breaking, and sentences with the word in small letters" "patch|1.2.1" "x (#6)"
for line in '- 移除舊指令（BREAKING）(#6)' '- 移除舊指令【BREAKING】(#6)' '- **Breaking:** x (#6)' '- **Breaking for direct consumers**: x (#6)' '- Breaking change: x (#6)' '- The other name（breaking）。 (#6)' '- x [breaking] (#6)'; do
  note "$line"; number "marked: $line" "major|2.0.0" "x (#6)"
done
note '- A long sentence with `code
  in it`. **BREAKING**: `x` is another command (#6)'; number "marked behind code that goes over two lines" "major|2.0.0" "x (#6)"
note '### Breaking changes

- x (#6)'; number "a heading Breaking changes with an entry" "major|2.0.0" "x (#6)"
skill plugins/alpha/skills/two 'disable-model-invocation: true
'; number "Claude can no longer run a skill" "major|2.0.0" "x (#6)"
note '- **BREAKING**: another way to call it (#6)'; number "an entry says BREAKING" "major|2.0.0" "x (#6)"
assert_eq "number: … and it is shown" "- **BREAKING**: another way to call it (#6)" "$(of marked)"
assert_eq "number: … so nothing is unmarked" "" "$(of problem | grep unmarked)"
echo f > "$R/plugins/alpha/fix.sh"; number "a commit with an exclamation mark" "major|2.0.0" "feat!: other (#6)"
echo f > "$R/plugins/alpha/fix.sh"; number "a commit with the footer BREAKING CHANGE" "major|2.0.0" "other (#6)

BREAKING CHANGE: call it in another way"
skill plugins/alpha/skills/one 'argument-hint: "[--fast]"
'; number "an option is gone from argument-hint" "patch|1.2.1" "x (#6)"
assert_eq "number: … which a person has to look at" "/one, its argument-hint does not name any more: --old" "$(of look)"
manifest plugins/alpha 1.3.0; number "the branch has a higher number already: counted from what is installed" "patch|1.2.1" "x (#6)"
assert_eq "number: … and it is said" "raised|plugin.json on the branch already says 1.3.0, and 1.2.0 is what is installed" "$(of problem | grep raised)"
g rm -q -r plugins/beta/skills; commit "gone (#8)"; push; direct; run --plugin beta
assert_eq "number: below 1.0.0 the second number is raised" "major|0.5.0" "$(of suggest | cut -d'|' -f1,2)"

# ── what is installed now ───────────────────────────────────────────────────
# spectra-scenario: idd-release / A person asks what the next version holds / where the published version is read
START; echo f > "$R/plugins/alpha/a.sh"; commit "a (#6)"; A1=$(g rev-parse HEAD); direct
published() { # label, expected how, expected commit, source of the entry, expected problem
  g checkout -q --force -B main "$A1"; market "$(entry alpha 1.2.0 "$4")"; echo "$1" > "$R/plugins/alpha/b.sh"
  commit "b (#6)"; push; direct; run
  assert_eq "installed now: $1" "1.2.0|$(printf %.12s "$3")|$2" "$(of published)"
  assert_eq "installed now: $1: what does not fit" "$5" "$(of problem | grep not-there)"
}
published "a commit id" "sha of marketplace.json" "$A1" "$(subdir acme/shop plugins/alpha "\"sha\": \"$A1\"")" ""
published "a path, and the tag of its version" "tag alpha-v1.2.0" "$BASE" '"./plugins/alpha"' ""
published "a branch" "tag alpha-v1.2.0" "$BASE" "$(subdir acme/shop plugins/alpha '"ref": "main"')" ""
published "a tag that is not there" "tag alpha-v1.2.0" "$BASE" "$(subdir acme/shop plugins/alpha '"ref": "alpha-v1.2"')" \
  "not-there|marketplace.json installs alpha from alpha-v1.2, and origin has no tag or branch of that name"
printf '{"full_name": "acme/shop"}' > "$GHFIX/repos_acme_old"
g push -q origin "$BASE:refs/tags/v1.2.0"
published "a repository as the source" "tag v1.2.0 of marketplace.json" "$BASE" '{"source": "github", "repo": "acme/shop", "ref": "v1.2.0"}' ""
published "the repository itself as the plugin" "tag v1.2.0" "$BASE" '"./"' ""
published "a repository as the source, by its address" "tag v1.2.0 of marketplace.json" "$BASE" '{"source": "url", "url": "https://github.com/acme/shop.git", "ref": "v1.2.0"}' ""
published "the earlier name of the repository" "tag alpha-v1.2.0 of marketplace.json" "$BASE" \
  "$(subdir acme/old plugins/alpha '"ref": "alpha-v1.2.0"')" ""
g tag -d alpha-v1.2.0 >/dev/null
published "a tag the clone does not have" "tag alpha-v1.2.0" "$BASE" '"./plugins/alpha"' ""
assert_eq "… and the check does not make it" "" "$(g tag)"
# A folder that was renamed since: its old name counts for the time before
for how in "tag alpha-v1.2.0" "the commit that set the version, there is no tag"; do
  START; market "$(entry alpha 1.2.0 '"./plugins/alpha"')"; commit "by path"; MINE=$(g rev-parse HEAD)
  manifest plugins/alpha 1.2.0; printf '{"name": "alpha", "version": "1.2.0", "description": "x"}' > "$R/plugins/alpha/.claude-plugin/plugin.json"; commit "set"; direct
  g rm -q -r plugins/alpha/skills/two; commit "no more two (#6)"; direct
  g mv plugins/alpha plugins/omega; market "$(entry alpha 1.2.0 '"./plugins/omega"')"; commit "move"; push; direct
  [ "$how" != "${how#tag}" ] || g push -q --delete origin alpha-v1.2.0
  run --plugin alpha
  assert_eq "a renamed folder, $how: the version, and what was merged before" "$BASE12|$how 3 gone: /two  2.0.0" \
    "$(of published | cut -d'|' -f2,3) $(of change | grep -c .) $(of breaks) $(of new) $(of suggest | cut -d'|' -f2)"
done
START; market "$(entry alpha 1.2.0 '"./plugins/alpha"')"; commit "by path"; g rm -q -r plugins/alpha/skills/two; commit "no more two (#6)"; direct
g mv plugins/alpha plugins/omega; market "$(entry alpha 1.2.0 '"./plugins/omega"')"; commit "move"; direct
g mv plugins/omega plugins/alpha; market "$(entry alpha 1.2.0 '"./plugins/alpha"')"; commit "move back"; push; direct
run --plugin alpha; assert_eq "a folder that was renamed and back: what was merged before" "$BASE12 gone: /two" "$(of published | cut -d'|' -f2) $(of breaks)"
g push -q origin "$BASE:refs/tags/alpha-v1.2.0"
START; echo '{ "name": ' > "$R/.claude-plugin/marketplace.json"; commit "broken"; A1=$(g rev-parse HEAD)
market "$(entry alpha 1.2.0 "$(subdir acme/shop plugins/alpha "\"sha\": \"$A1\"")")"; echo f > "$R/plugins/alpha/a.sh"; commit "a (#6)"; push; direct; run --plugin alpha
assert_eq "a marketplace.json that was broken in the published commit" "0 1.2.0 patch" "$RC $(of published | cut -d'|' -f1) $(of suggest | cut -d'|' -f1)"

# ── what a change, an entry and an issue are ────────────────────────────────
# spectra-scenario: idd-release / A person asks what the next version holds / what names an issue
START; issue 21 closed "One"; issue 22 closed "Two"; issue 23 closed "Three"; issue 24 closed "Four"
note '### Fixed

- A (acme/shop#21)
- B (https://github.com/acme/shop/issues/22), not other/repo#24
- Taken back (#31)'
commit "first half"; A1=$(g rev-parse HEAD); echo f > "$R/plugins/alpha/a.sh"; commit "second half"; A2=$(g rev-parse HEAD)
merged 30 "$A1" "$A2"; merged 30 "$A2"      # rebased: both commits are of this pull request, which names the last one
pull 30 "Two commits (#24)" '- a thing. Refs acme/shop#21\n- this fixes #22, #23\n- not `Refs #6`, and no other/repo#6'
echo f > "$R/plugins/alpha/b.sh"; commit "after the review of the pull request (#30)"; direct       # its own commit, whatever its title says
echo f > "$R/plugins/alpha/c.sh"; commit 'Revert "Two commits (#30)" (#31)'; merged 31; pull 31 'Revert \"Two commits\"' ""
echo f > "$R/plugins/alpha/d.sh"; commit "a (#404)"; direct
echo f > "$R/plugins/alpha/e.sh"; commit "by hand

Refs #21"; direct
push; run --plugin alpha
assert_eq "what names an issue: every row" "$(g rev-parse --short=12 HEAD)|by hand|e.sh|#21
$(g rev-parse --short=12 HEAD~1)|a (#404)|d.sh|#404 (not read)
PR #31|Revert \"Two commits\"|c.sh|names no issue; PR #30
$(g rev-parse --short=12 HEAD~3)|after the review of the pull request (#30)|b.sh|names no issue; PR #30
PR #30|Two commits (#24)|CHANGELOG.md, a.sh|#21, #22, #23, #24" "$(of change)"
assert_eq "what names an issue: … and what the changelog says" "#21|closed|changelog: pending|One
#22|closed|changelog: pending|Two
#23|closed|changelog: no|Three
#24|closed|changelog: no|Four" "$(of issue)"
assert_eq "what names an issue: … a change that could not be read is not called silent" \
  "no-changelog|these changes name no issue, and no entry names their pull request: $(g rev-parse --short=12 HEAD~3)" "$(of problem | grep 'name no issue')"
assert_exit "what names an issue: … and the exit code says it" 1 "$RC"

START; mkdir -p "$R/docs"; echo f > "$R/plugins/alpha/a.sh"; commit "part one"; A1=$(g rev-parse HEAD); echo f > "$R/docs/x"; commit "part two"; A2=$(g rev-parse HEAD); merged 32 "$A1" "$A2"
echo f > "$R/plugins/alpha/b.sh"; commit "Merge pull request #30 from acme/by-hand"; direct
pull 32 "Rebased" '<!-- such as: Closes #6 -->\n**Closes** #21, and the text `<!--`\n\nFixes: \r\n\r\n- #22 the first (see #7)\r\n- [x] #23\r\n\r\nIt ends with `-->`.'; push; run --plugin alpha
assert_eq "what names an issue: a rebased pull request whose last commit is beside the plugin, and a title written by hand" \
  "$(g rev-parse --short=12 HEAD)|Merge pull request #30 from acme/by-hand|b.sh|names no issue; PR #30
PR #32|Rebased|a.sh|#21, #22, #23" "$(of change)"
# main merged into the branch of a pull request: the numbers in the title of that merge are those of other changes
START; g checkout -q -b topic2; echo f > "$R/plugins/alpha/a.sh"; commit "fix: a (#21)"; g checkout -q -b inner; echo f > "$R/plugins/alpha/i.sh"; commit "no number"
g checkout -q topic2; echo f > "$R/plugins/alpha/t.sh"; commit "more"; g merge -q --no-ff -m "Merge PR #31: what was left (#24)" inner
g checkout -q main; echo f > "$R/plugins/alpha/b.sh"; commit "fix: b (#22)"; direct; g checkout -q topic2; g merge -q --no-ff -m "Merge main (#22, #23) into topic2" main
g checkout -q main; g merge -q --no-ff -m "Merge pull request #11 from acme/topic2" topic2; push; run --plugin alpha
assert_eq "what names an issue: not the title of a merge of main" "PR #11|Fix a thing|a.sh, i.sh, t.sh|#21, #24; PR #31
$(g rev-parse --short=12 HEAD^1)|fix: b (#22)|b.sh|#22" "$(of change)"
g branch -q -D topic2 inner

# spectra-scenario: idd-release / A person asks what the next version holds / what an entry is
START; echo f > "$R/plugins/alpha/a.sh"; note '- An example, which is no heading (#6):

  ```
## [1.2.0] - 2026-01-01
  ```

- After the example (#8)'
sed 's/^- A thing (#1)$/- A thing, in better words (#1), taken back by #9\
- Late, without a number/' "$R/plugins/alpha/CHANGELOG.md" > "$W/changelog" && cp "$W/changelog" "$R/plugins/alpha/CHANGELOG.md"
commit "a (#6, #8)"; push; direct; run --plugin alpha
assert_eq "what an entry is: below a heading in a fence it is still pending" "changelog: pending
changelog: pending" "$(of issue | cut -d'|' -f3)"
assert_eq "what an entry is: one that came late, and one that only reads differently" \
  "late|[1.2.0] was released before it got this entry: Late, without a number" "$(of problem)"
START; printf '# Changelog\n\n## [Unreleased]\n\n## [1.2.0] - 2026-02-01\n\n- Of another release (#7)\n\n## [1.1.0]\n\n- A thing (#1)\n' > "$R/plugins/alpha/CHANGELOG.md"
commit "a (#6)"; push; direct; run --plugin alpha
assert_eq "what an entry is: a released heading that was given to other entries" \
  "late|[1.2.0] was released before it got this entry: Of another release (#7)" "$(of problem | grep late)"
START; mkdir "$R/shared"; g mv plugins/alpha/skills shared/skills; ln -s ../../shared/skills "$R/plugins/alpha/skills"
g mv plugins/alpha/CHANGELOG.md CHANGELOG.md; ln -s ../../CHANGELOG.md "$R/plugins/alpha/CHANGELOG.md"
sed 's/^## \[Unreleased\]$/&\
\
- x (#6)/' "$R/CHANGELOG.md" > "$W/changelog" && cp "$W/changelog" "$R/CHANGELOG.md"
commit "links (#6)"; push; direct; run --plugin alpha
assert_eq "a folder that became a link: not taken for gone, and said" "|a link or a submodule, which was not compared: skills|changelog: pending" \
  "$(of breaks)|$(of look)|$(of issue | cut -d'|' -f3)"

# ── what was not read is said ───────────────────────────────────────────────
# spectra-scenario: idd-release / Something cannot be read / the answers that are not complete
START; echo f > "$R/plugins/alpha/a.sh"; commit "a (#404)"; push; direct; run --plugin alpha
assert_exit "an issue that cannot be read: exit code 1" 1 "$RC"
assert_grep "… and it is named" "#404" "$(of unknown)"
assert_eq "… and the rest is there" "patch|1.2.1|nothing that is new or stops working was found" "$(of suggest)"
START; echo f > "$R/plugins/alpha/a.sh"; commit "a (#6)"; push; run --plugin alpha
assert_exit "the pull request of a commit cannot be read: exit code 1" 1 "$RC"
direct; put "$(runs_path)" 'not JSON'; run --plugin alpha
assert_exit "the checks cannot be read: exit code 1" 1 "$RC"
assert_grep "… said, and not taken for passed" "the checks of the branch" "$(of unknown)"
assert_eq "… without a row ci" "" "$(of ci)"
ci_case() { checks "$2"; run --plugin alpha; assert_eq "ci: $1" "$3" "$(of ci)"; assert_eq "ci: $1: a problem or not" "$4" "$(of problem | grep '^ci')"; }
ci_case "one failed" "$GREEN, {\"name\": \"b\", \"status\": \"completed\", \"conclusion\": \"timed_out\"}" "failed|b
passed|1" "ci|not every check of the branch has passed"
ci_case "one is running" "{\"name\": \"b\", \"status\": \"in_progress\"}" "running|b
passed|0" "ci|not every check of the branch has passed"
ci_case "none" "" "none" "ci|GitHub has no check for this commit, and there are no workflows"
mkdir -p "$R/.github/workflows"; echo x > "$R/.github/workflows/t.yml"; commit "ci (#6)"; push; direct
ci_case "none yet" "" "none" "ci|GitHub has no check for this commit, and there are workflows: it may be too early"
ci_case "one of two with the same name failed" "{\"name\": \"suites\", \"status\": \"completed\", \"conclusion\": \"failure\"}, $GREEN" "failed|suites
passed|0" "ci|not every check of the branch has passed"
checks "$GREEN"; put "/commits/$(g rev-parse HEAD)/status?per_page=100" '{"statuses": [{"context": "old", "state": "failure"}]}'; run --plugin alpha
assert_eq "ci: a commit status failed" "failed|old
passed|1" "$(of ci)"
ci_case "all passed" "$GREEN" "passed|1" ""
git clone -q --depth 1 "file://$W/o.git" "$W/shallow"
OUT=$(GHFIX="$GHFIX" IDD_GH_BIN="$W/gh-stub" python3 -I "$SCRIPT" check --repo-root "$W/shallow" --repo acme/shop); RC=$?
assert_exit "a shallow clone: exit code 1" 1 "$RC"
assert_grep "… and how to go on" 'git fetch --unshallow origin' "$(of unknown)"
run --plugin delta; assert_exit "a plugin that is not there: exit code 3" 3 "$RC"
assert_grep "… and which ones are" "alpha, beta, gamma" "$(cat "$W/err")"
run --plugins alpha; assert_exit "an option that is not there: exit code 2" 2 "$RC"
START; g rm -q .claude-plugin/marketplace.json; commit "no marketplace"; push; run
assert_exit "no marketplace: exit code 3" 3 "$RC"
START; market "$FAR"; commit "only of another repository"; push; run
assert_exit "no plugin of this repository: exit code 3" 3 "$RC"
START; push; run
assert_eq "nothing changed since: one row for each plugin, exit code 0" "0 alpha
beta
gamma" "$RC $(of nothing)"
START; market "$ALPHA, $FAR"; commit "x"; push; printf 'not JSON' > "$GHFIX/repos_other_repo"; run
assert_eq "another repository that cannot be read: said, and the rest is there" "1 alpha 1" "$RC $(of nothing) $(of unknown | grep -c '^far: ')"
mv "$GHFIX/repos_other_repo" "$W/other-repo"

# A plugin whose folder is not there any more, and one that downloads an executable
START; market "$(entry alpha 1.2.0 '"./plugins/before"'), $(entry beta 0.4.0 '"./plugins/beta"')"; commit "x"; push; run
assert_eq "a folder that is not on the branch: said, and the rest is there" \
  "1 beta alpha: marketplace.json installs it from plugins/before, which is not on main" "$RC $(of nothing) $(of unknown)"
run --plugin alpha; assert_eq "… also when it is the one that was named" "1 1" "$RC $(of unknown | grep -c '^alpha: ')"
START; printf '{"version": "1.2.0", "binaryVersion": "1.1.0", "binaries": {"tool": {"version": "0.3.0"}, "odd": 1}}' > "$R/plugins/alpha/.claude-plugin/plugin.json"
mkdir "$R/plugins/alpha/bin"; echo 'curl "https://github.com/$REPO/releases/download/v1/x"' > "$R/plugins/alpha/bin/get"; echo 'echo no' > "$R/plugins/alpha/bin/other"
commit "a (#6)"; push; direct; run --plugin alpha
assert_eq "a plugin that downloads an executable: where that is seen" "tool in plugin.json|0.3.0
odd in plugin.json|?
binaryVersion in plugin.json|1.1.0
bin/get|?" "$(of binary)"

# What cannot be compared does not hide the rest; nor does a repository that does not answer
START; echo '{ // c' > "$R/plugins/alpha/.mcp.json"; commit "a (#6)"; push; direct; run --plugin alpha
assert_eq "a file that is no JSON: said, and the changelog and the number are there" "1 1 patch|1.2.1 empty no-changelog" \
  "$RC $(of unknown | grep -c 'alpha is not valid JSON') $(of suggest | cut -d'|' -f1,2) $(of problem | cut -d'|' -f1 | tr '\n' ' ' | sed 's/ $//')"
mv "$GHFIX/repos_acme_shop" "$W/away"; run --plugin alpha; mv "$W/away" "$GHFIX/repos_acme_shop"
assert_eq "the repository does not answer: said, and the rest is there" "1 1 1" "$RC $(of unknown | grep -c '^the repository acme/shop') $(of change | grep -c .)"
# Values of marketplace.json that are none: each is said, and no command gets to see them as an option or a refspec
odd() { # label, the source of alpha, expected reason
  START; market "$(entry alpha 1.2.0 "$2"), $(entry beta 0.4.0 '"./plugins/beta"')"; commit "x"; push; run
  assert_eq "$1: said, and the rest is there" "1 beta 1" "$RC $(of nothing) $(of unknown | grep -c "^alpha: $3")"
}
odd "a sha that is a refspec" "$(subdir acme/shop plugins/alpha '"sha": "+refs/heads/main:refs/heads/made"')" "the sha of marketplace.json is no commit: +refs"
assert_eq "… and no branch was made" "" "$(g branch --list made)"
odd "a sha that is a number" "$(subdir acme/shop plugins/alpha '"sha": 123')" "the sha of marketplace.json is no commit: 123"
odd "a folder with a NUL" '"./plugins/a\u0000b"' "git ls-tree: "
START; market "$(entry alpha 1.2.0 "$(subdir acme/shop plugins/alpha '"ref": "alpha-v1.9.9"')"), $(entry beta 0.4.0 '"./plugins/beta"')"
manifest plugins/alpha 1.2.0; commit "x"; push; run --plugin beta
assert_eq "a tag that is not there, of a plugin that was not named: said all the same" \
  "not-there|marketplace.json installs alpha from alpha-v1.9.9, and origin has no tag or branch of that name" "$(of problem)"
START; printf '{"name": "beta"}' > "$R/plugins/beta/.claude-plugin/plugin.json"; market "$(entry alpha 1.2.0 '"./plugins/alpha"'), {\"name\": \"beta\", \"source\": \"./plugins/beta\"}"; commit "x"; push; run
assert_eq "a plugin without a version: said" "1 alpha 1" "$RC $(of nothing) $(of unknown | grep -c '^beta: it has no version')"
# Settings of the user that change what git prints
START; echo f > "$R/plugins/alpha/a.sh"; commit "修正　全形 👨‍💻 (#6)"
SIGNED=$(g cat-file commit HEAD | awk '{ print } /^committer / { print "gpgsig -----BEGIN PGP SIGNATURE-----\n \n x\n -----END PGP SIGNATURE-----" }' | g hash-object -t commit -w --stdin)
g reset -q --hard "$SIGNED"; push; direct; g config log.showSignature true; g config i18n.logOutputEncoding big5; run --plugin alpha
assert_eq "settings of the user: a signed commit with a Chinese title" "0 $(printf %.12s "$SIGNED")|修正　全形 👨‍💻 (#6)|a.sh|#6" "$RC $(of change)"
g config --unset log.showSignature; g config --unset i18n.logOutputEncoding
g remote set-url origin "$W/gone.git"; run; g remote set-url origin "$W/o.git"
assert_grep "a failure of git: the reason, not its last line" "git ls-remote: fatal: " "$(of unknown)"

# ── may it go out now ───────────────────────────────────────────────────────
# spectra-scenario: idd-release / A person chooses to publish / what stands against it
DEPLOY="$W/deploy"; mkdir -p "$DEPLOY/.claude-plugin"
deploy() { printf '{"name": "harness-devtools", "version": "%s"}' "$1" > "$DEPLOY/.claude-plugin/plugin.json"; }
ready() { # label, the expected rows (one pattern for each), commit of the check, [more arguments]; $ON is the plugin
  local label="$1" rows="$2" commit="$3"; shift 3
  OUT=$(CLAUDE_CODE_REMOTE="${CLOUD:-}" IDD_PLUGIN_DIRS="$DEPLOY" HOME="$W" python3 -I "$SCRIPT" ready --repo-root "$R" --plugin "${ON:-alpha}" --commit "$commit" "$@" 2>&1); RC=$?
  assert_exit "ready: $label" "$(case "$rows" in *"ok	main"*) echo 0 ;; *) echo 1 ;; esac)" "$RC"
  assert_eq "ready: $label: the number of rows" "$(printf '%s\n' "$rows" | grep -c .)" "$(printf '%s\n' "$OUT" | grep -c .)"
  while IFS= read -r row; do assert_grep "ready: $label: what it says" "$row" "$OUT"; done <<< "$rows"
}
START; push; deploy 3.5.0
ready "nothing" "ok	main	$BASE12" "$BASE12"
CLOUD=true ready "a cloud session" "a cloud session cannot push a tag" "$BASE12"
ON=delta ready "a plugin that is not in plugins/" "plugins/delta is not on main, and plugin-deploy publishes only" "$BASE12"
echo x > "$R/extra"; ready "a file that is not committed" "not committed" "$BASE12"
g config status.showUntrackedFiles no; ready "… also when the user does not want to see it" "not committed" "$BASE12"; g config --unset status.showUntrackedFiles
commit "prepare"; OWN=$(g rev-parse --short HEAD)
ready "a commit that origin does not have" "commits that origin does not have: $OWN prepare. When a release that did not go out left them, \`git reset --keep origin/main\`" "$BASE12"
ready "the commit of this release" "local	$(g rev-parse --short=12 HEAD)	prepare	extra
ok	main	$BASE12" "$BASE12" --prepared
echo x > "$R/plugins/alpha/wip.sh"; commit "wip: half done"
ready "a commit that is not of this release is shown too" "local	$(g rev-parse --short=12 HEAD)	wip: half done	plugins/alpha/wip.sh
local	$(g rev-parse --short=12 HEAD~1)	prepare	extra
ok	main	$BASE12" "$BASE12" --prepared; g reset -q --hard HEAD~1
echo x > "$R/plugins/alpha/wip.sh"; manifest plugins/alpha 1.3.0; git -C "$R" mv extra extra2
ready "what is not committed is shown too" "local	$(g rev-parse --short=12 HEAD)	prepare	extra
local	not committed		extra, extra2, plugins/alpha/.claude-plugin/plugin.json, plugins/alpha/wip.sh
ok	main	$BASE12" "$BASE12" --prepared; g reset -q --hard; rm "$R/plugins/alpha/wip.sh"
git clone -q "$W/o.git" "$W/other"; git -C "$W/other" commit -q --allow-empty -m "feat!: of somebody else"; git -C "$W/other" push -q origin main
NEXT=$(git -C "$W/other" rev-parse HEAD)
MOVED="main moved to $(printf %.12s "$NEXT") after the check: start again
$OWN prepare. When a release that did not go out left them, \`git reset --keep origin/main\`
local	"
ready "somebody pushed after the check" "$MOVED" "$BASE12" --prepared
g rebase -q origin/main; OWN=$(g rev-parse --short HEAD)
ready "… and a rebase does not help" "$(printf '%s' "$MOVED" | sed "s/^.* prepare/$OWN prepare/")" "$BASE12" --prepared
g reset -q --keep origin/main; ready "… and dropping the commits does" "ok	main	$(printf %.12s "$NEXT")" "$NEXT"
ready "main moved after the check" "after the check: start again" "$BASE12"
commit_out() { echo "$1" > "$R/plugins/alpha/out"; commit "$1"; }
commit_out "release: alpha v1.3.0"; OWN=$(g rev-parse --short HEAD); g push -q origin main
ready "the push arrived, and the answer did not" "origin/main has the commits of this checkout already: $OWN release: alpha v1.3.0. When the release is one of them, it is out" "$(printf %.12s "$NEXT")" --prepared
git -C "$W/other" pull -q; git -C "$W/other" commit -q --allow-empty -m "on top"; git -C "$W/other" push -q origin main
ready "… and somebody pushed on top of it" "origin/main has the commits of this checkout already: $OWN release: alpha v1.3.0. When the release is one of them, it is out" "$(printf %.12s "$NEXT")" --prepared
g reset -q --hard "$NEXT"; ready "… but not when the release is not in the checkout" "after the check: start again
behind origin" "$(printf %.12s "$NEXT")" --prepared
g remote set-url origin "$W/gone.git"; ready "origin cannot be read" "git ls-remote: " "$BASE12" --prepared; g remote set-url origin "$W/o.git"
g reset -q --hard "$BASE"; ready "a clone that is behind" "behind origin: \`git merge --ff-only origin/main\`" "$(git -C "$W/other" rev-parse HEAD)"
START; push; g checkout -q -b beside; ready "another branch" "the checkout is on beside" "$BASE12"; g checkout -q main
deploy 3.4.9; ready "a harness-devtools that is too old" "harness-devtools 3.5.0 or later publishes" "$BASE12"
assert_grep "… and a running session keeps the old one" "then restart Claude Code" "$OUT"
OUT=$(python3 -I "$SCRIPT" ready --repo-root "$R" --plugin alpha --commit main 2>&1); assert_exit "ready: a commit that is none" 2 $?

# ── the installed plugin ────────────────────────────────────────────────────
# spectra-scenario: idd-release / A released version is installed once more / the answers
inst() { OUT=$(INSTALLED="${INSTALLED:-$SHA7}" IDD_CLAUDE_BIN="${CLAUDE_STUB:-$W/claude-stub}" python3 -I "$SCRIPT" installed --repo-root "${CLONE:-$R}" --marketplace "$1" --plugin "$2" --version "$3" --commit "$4"); RC=$?; }
SHA7=0000000000000000000000000000000000000007
inst acme/shop alpha 1.3.0 $SHA7; assert_eq "installed: the version and the commit" "0 alpha|1.3.0|$SHA7" "$RC $(of ok)"
inst acme/shop alpha 1.4.0 $SHA7; assert_eq "installed: another version" "1 alpha|1.3.0|$SHA7|expected 1.4.0 $SHA7" "$RC $(of wrong)"
inst acme/shop alpha 1.3.0 "$BASE"; assert_eq "installed: another commit" "1 alpha|1.3.0|$SHA7|expected 1.3.0 $BASE" "$RC $(of wrong)"
START; echo f > "$R/plugins/beta/a.sh"; commit "beta"; LATER=$(g rev-parse HEAD); echo f > "$R/plugins/alpha/a.sh"; commit "alpha"; LAST=$(g rev-parse HEAD); push
INSTALLED=$LATER inst acme/shop alpha 1.3.0 "$BASE"
assert_eq "installed: a later commit, with the same files of the plugin" "0 alpha|1.3.0|$LATER|a later commit, with the same files of the plugin" "$RC $(of ok)"
INSTALLED=$LAST inst acme/shop alpha 1.3.0 "$BASE"; assert_eq "installed: a later commit that changed the plugin" "1" "$RC"
INSTALLED=$BASE inst acme/shop alpha 1.3.0 "$LATER"; assert_eq "installed: an earlier commit, with the same files" "1" "$RC"
WARN='dependency "x@y" was not installed' inst acme/shop alpha 1.3.0 $SHA7
assert_eq "installed: a warning of Claude Code is passed on" "0 alpha|dependency \"x@y\" was not installed" "$RC $(of warning)"
WARN='dependency "x@y" was not installed' BROKEN='"Dependency \"x@y\" is not installed", "Dependency \"z@y\" is not installed", "Hook load failed"' inst acme/shop alpha 1.3.0 $SHA7
assert_eq "installed: … and why it does not load, without what was said already" "0 alpha|dependency \"x@y\" was not installed
alpha|Dependency \"z@y\" is not installed
alpha|Hook load failed" "$RC $(of warning)"
NEEDS='"there", "there@^1.0.0", "there@shop-market@~1.0", {"name": "x", "marketplace": "y"}, {"name": "zz", "marketplace": "other"}' WARN='dependency "x@y" was not installed' BROKEN='"Dependency \"x@y\" is not installed"' \
  inst acme/shop alpha 1.3.0 $SHA7
assert_eq "installed: a dependency that is missing and that Claude Code does not name" "0 alpha|dependency \"x@y\" was not installed
alpha|dependency \"zz@other\" is not installed, and the install did not say so: does allowCrossMarketplaceDependenciesOn of marketplace.json name its marketplace?" "$RC $(of warning)"
LIST='error: unknown option' inst acme/shop alpha 1.3.0 $SHA7
assert_eq "installed: a Claude Code that does not say whether it loads" "0 1" "$RC $(of warning | grep -c 'not known whether the plugin loads')"
CLAUDE_CODE_PLUGIN_CACHE_DIR="$W/of-the-user" inst acme/shop alpha 1.3.0 $SHA7; assert_exit "installed: another folder for plugins that the user set is left alone" 0 "$RC"
inst acme/shop alpha 1.3.0 "$BASE12" 2>/dev/null; assert_exit "installed: a commit that is not whole" 2 "$RC"
CLONE="$W/none" inst acme/shop alpha 1.3.0 "$BASE"; assert_eq "installed: another commit, and no clone to compare it" "2 1" "$RC $(of unknown | grep -c 'was not compared')"
inst acme/shop delta 1.3.0 $SHA7; assert_eq "installed: it cannot be installed" "2 delta|claude plugin install: Plugin delta@shop-market not found" "$RC $(of unknown)"
inst acme/no alpha 1.3.0 $SHA7; assert_eq "installed: the marketplace cannot be read" "2 alpha|claude plugin marketplace: no marketplace at acme/no" "$RC $(of unknown)"
CLAUDE_STUB="$W/none" inst acme/shop alpha 1.3.0 $SHA7; assert_exit "installed: there is no claude" 2 "$RC"

# ── what the skill says and runs ────────────────────────────────────────────
# spectra-scenario: idd-release / Nobody is there to decide / the block that decides it
SKILL="$PLUGIN/skills/idd-release/SKILL.md"
block() { # heading of the step — its first bash block, with the folder filled in
  awk -v h="$1" '$0 ~ "^### " h { on = 1; next } on && /^```bash$/ { b = 1; next } b && /^```$/ { exit } b' "$SKILL" | sed "s#'<CWD>'#'$R'#"
}
START; push
step3() { block 'Step 3:' > "$W/step3.sh"; OUT=$(env -u IDD_ALL_UNATTENDED CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$W/step3.sh" 2>&1); }
step3; assert_eq "Step 3: a person is there" "ATTENDED" "$OUT"
( . "$PLUGIN/scripts/lib/unattended-state.sh" && mark_unattended "$R" idd-all ) >/dev/null 2>&1
step3; assert_eq "Step 3: the unattended mark is set" "UNATTENDED: print the check, ask nothing, publish nothing" "$OUT"
( . "$PLUGIN/scripts/lib/unattended-state.sh" && clear_unattended "$R" ) >/dev/null 2>&1
# The sentences that only the skill carries
for words in 'Skill(skill="harness-devtools:plugin-deploy"' 'commit，**不推**' '印出 Step 2，加一行「沒有發布' '選項是這三個，不加別的' '有任何一列 `stop` 時不列「發布」' \
             '不 rebase，也不重跑' '不刪 tag、不強推' 'git reset --keep origin/<預設 branch>'; do
  assert_grep "the skill says: $words" "$words" "$(cat "$SKILL")"
done
# Its commands, with the values filled in, are commands of the program
call() { # subcommand — the line of the skill that runs it, as a person would fill it in
  grep -oE "^\`python3 -I [^\`]*release-scope\.py\" $1 [^\`]*\`" "$SKILL" | tr -d '\`' | sed "s#'<CWD>'#'$R'#; s#<plugin>#alpha#; s#<OWNER/REPO>#acme/shop#; s#<版本>#1.3.0#; s#<Step 1[^>]*>#$BASE12#; s#<發版的 commit[^>]*>#$SHA7#"
}
call ready > "$W/call.sh"; deploy 3.5.0; OUT=$(CLAUDE_CODE_REMOTE='' CLAUDE_PLUGIN_ROOT="$PLUGIN" IDD_PLUGIN_DIRS="$DEPLOY" HOME="$W" bash "$W/call.sh" 2>&1)
assert_eq "the command ready of the skill runs" "ok	main	$BASE12" "$OUT"
call installed > "$W/call.sh"; OUT=$(CLAUDE_PLUGIN_ROOT="$PLUGIN" INSTALLED=$SHA7 IDD_CLAUDE_BIN="$W/claude-stub" bash "$W/call.sh" 2>&1)
assert_eq "the command installed of the skill runs" "ok	alpha	1.3.0	$SHA7" "$OUT"
assert_eq "no other skill calls idd-release" "" "$(grep -lE 'Skill\([^)]*idd-release' "$PLUGIN"/skills/*/SKILL.md | grep -v '/idd-release/')"
block 'Step 1:' > "$W/step1.sh"
OUT=$(CLAUDE_PLUGIN_ROOT="$PLUGIN" GHFIX="$GHFIX" IDD_GH_BIN="$W/gh-stub" bash "$W/step1.sh" 2>&1); assert_grep "Step 1: the block runs the check" "origin is no repository of GitHub" "$OUT"
for word in empty no-changelog late unmarked open ci raised not-there; do   # every kind of problem is explained
  assert_grep_re "the program prints the problem $word" "\"problem\", \"$word\"" "$(cat "$SCRIPT")"
  assert_grep "… and the skill says what to do about it" "| \`$word\` |" "$(cat "$SKILL")"
done
assert_grep "the skill says what to do when origin cannot be read" 'git ls-remote`' "$(cat "$SKILL")"
for word in 'moved … after the check' 'has the commits of this checkout already'; do   # what ready says when plugin-deploy stopped
  assert_grep "the skill names a row of ready: $word" "$word\`" "$(cat "$SKILL")"
  assert_grep "… and the program says it" "${word#*… }" "$(cat "$SCRIPT")"
done
assert_eq "the program has no other problem" 8 "$(grep -oE '"problem", "[a-z-]+"' "$SCRIPT" | sort -u | grep -c .)"
part() { awk -v h="$1" '$0 ~ "^### " h { on = 1; next } on && /^### / { exit } on' "$SKILL"; }    # the text of one step
for want in 'Step 2:|每一列都要自己對一次' 'Step 2:|先讀那幾列指到的段落' 'Step 2:|執行檔先發布' 'Step 3:|雲端 session 一定有一列' 'Step 4:|再跑一次 Step 3 的 `ready`，commit 用同一個' \
            'Step 4:|再跑一次 `ready`，這次加上 `--prepared`' 'Step 4:|`local` 的每一列' 'Step 5:|先再跑一次 Step 3 的 `ready`，commit 用同一個，加上 `--prepared`' \
            'Step 5:|不 rebase' 'Step 5:|什麼都不拿掉' 'Step 5:|`git log --oneline origin/<預設 branch>..HEAD`：只有這次發版的 commit 才往下' 'Step 6:|發布之後要做的'; do
  assert_grep "what the spec asks of the skill, ${want%%|*} ${want#*|}" "${want#*|}" "$(part "${want%%|*}")"
done
refute_grep_re "the skill pushes and tags nothing by itself" '^ *git (push|tag)|`git (push|tag [^-])' "$(cat "$SKILL")"

print_summary "release-scope"
