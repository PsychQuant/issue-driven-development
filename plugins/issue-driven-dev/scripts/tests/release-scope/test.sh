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
for a in "$@"; do case "$a" in repos/*) p="$a" ;; esac; done
f="$GHFIX/$(printf '%s' "$p" | tr '/?&=' '____')"
if [ -f "$f" ]; then cat "$f"; else echo "gh: Not Found (HTTP 404)" >&2; exit 1; fi
STUB
cat > "$W/claude-stub" <<'STUB'
#!/usr/bin/env bash
# claude plugin marketplace add SOURCE · claude plugin install NAME@MARKET
case "$CLAUDE_CONFIG_DIR" in ''|"$HOME/.claude") echo "the configuration of the user was used" >&2; exit 9 ;; esac
mkdir -p "$CLAUDE_CONFIG_DIR/plugins"; cd "$CLAUDE_CONFIG_DIR/plugins" || exit 9
case "$2" in
  marketplace) [ "$4" = acme/shop ] || { echo "no marketplace at $4" >&2; exit 1; }
               echo '{"shop-market": {}}' > known_marketplaces.json ;;
  install) [ "$3" = alpha@shop-market ] || { echo "Plugin $3 not found" >&2; exit 1; }
           printf '{"plugins": {"%s": [{"version": "1.3.0", "gitCommitSha": "%040d"}]}}' "$3" 7 > installed_plugins.json ;;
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
push() { g push -q --force origin main; checks "$GREEN"; }
direct() { put "/commits/$(g rev-parse "${1:-HEAD}")/pulls" '[]'; }   # no pull request brought this commit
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
git init -q --bare -b main "$W/o.git"
git init -q -b main "$R"; g remote add origin "$W/o.git"
manifest plugins/alpha 1.2.0; manifest plugins/beta 0.4.0; manifest plugins/gamma 2.0.0
skill plugins/alpha/skills/one 'argument-hint: "[--fast] [--old]"
'
skill plugins/alpha/skills/two; mkdir -p "$R/plugins/alpha/agents"; echo x > "$R/plugins/alpha/agents/helper.md"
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
commit "Add three (#10)"
g checkout -q -b topic; echo y > "$R/plugins/alpha/skills/one/more.md"; commit "fix: a thing (#6)"
g checkout -q main; g merge -q --no-ff -m "Merge pull request #11 from acme/topic" topic
skill plugins/alpha/skills/two 'user-invocable: false
'
commit "tidy the menu"; C12=$(g rev-parse HEAD)
echo z > "$R/plugins/beta/notes.md"; commit "beta only (#8)"
push; HEAD12=$(g rev-parse --short=12 HEAD)
issue 5 open "Three"; issue 6 closed 'A\ttab'; issue 8 closed "Beta"
pull 10 "Add the skill three" "Refs #5"; pull 11 "Fix a thing" ""; pull 12 "Tidy the menu" "no number here"
put "/commits/$C12/pulls" "[{\"number\": 12, \"merge_commit_sha\": \"$C12\"}]"; direct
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
problem	late	[1.2.0] was released before it got its entry for #7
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
g rm -q -r plugins/alpha/skills/one; number "a skill is gone" "major|2.0.0" "x (#6)"
g rm -q plugins/alpha/agents/helper.md; number "an agent is gone" "major|2.0.0" "x (#6)"
skill plugins/alpha/skills/two 'user-invocable: false
'; number "a skill can no longer be typed" "major|2.0.0" "x (#6)"
skill plugins/alpha/skills/two 'disable-model-invocation: true
'; number "Claude can no longer run a skill" "major|2.0.0" "x (#6)"
note '- **BREAKING**: another way to call it (#6)'; number "an entry says BREAKING" "major|2.0.0" "x (#6)"
assert_eq "number: … and it is shown" "- **BREAKING**: another way to call it (#6)" "$(of marked)"
assert_eq "number: … so nothing is unmarked" "" "$(of problem | grep unmarked)"
echo f > "$R/plugins/alpha/fix.sh"; number "a commit with an exclamation mark" "major|2.0.0" "feat!: other (#6)"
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
  "not-there|marketplace.json installs alpha-v1.2, and origin has no tag or branch of that name"
printf '{"full_name": "acme/shop"}' > "$GHFIX/repos_acme_old"
published "the earlier name of the repository" "tag alpha-v1.2.0 of marketplace.json" "$BASE" \
  "$(subdir acme/old plugins/alpha '"ref": "alpha-v1.2.0"')" ""
g tag -d alpha-v1.2.0 >/dev/null
published "a tag the clone does not have" "tag alpha-v1.2.0" "$BASE" '"./plugins/alpha"' ""
assert_eq "… and the check does not make it" "" "$(g tag)"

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
ci_case "none" "" "none" "ci|GitHub has no check for this commit"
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

# ── may it go out now ───────────────────────────────────────────────────────
# spectra-scenario: idd-release / A person chooses to publish / what stands against it
DEPLOY="$W/deploy"; mkdir -p "$DEPLOY/.claude-plugin"
deploy() { printf '{"name": "harness-devtools", "version": "%s"}' "$1" > "$DEPLOY/.claude-plugin/plugin.json"; }
ready() { # label, expected exit code, expected words, commit of the check, [CLAUDE_CODE_REMOTE]
  OUT=$(CLAUDE_CODE_REMOTE="${5:-}" IDD_PLUGIN_DIRS="$DEPLOY" HOME="$W" python3 -I "$SCRIPT" ready --repo-root "$R" --commit "$4" 2>&1); RC=$?
  assert_exit "ready: $1" "$2" "$RC"; assert_grep "ready: $1: what it says" "$3" "$OUT"
  assert_eq "ready: $1: one row" 1 "$(printf '%s\n' "$OUT" | grep -c .)"
}
START; push; deploy 3.5.0
ready "nothing" 0 "ok	main	$BASE12" "$BASE12"
ready "a cloud session" 1 "a cloud session cannot push a tag" "$BASE12" true
echo x > "$R/extra"; ready "a file that is not committed" 1 "not committed" "$BASE12"
commit "x"; ready "a commit that origin does not have" 1 "is not main of origin" "$BASE12"
push; ready "main moved after the check" 1 "after the check: start again" "$BASE12"
g checkout -q -b other; ready "another branch" 1 "the checkout is on other" "$(g rev-parse HEAD)"; g checkout -q main
deploy 3.4.9; ready "a harness-devtools that is too old" 1 "harness-devtools 3.5.0 or later publishes" "$(g rev-parse HEAD)"
OUT=$(python3 -I "$SCRIPT" ready --repo-root "$R" --commit main 2>&1); assert_exit "ready: a commit that is none" 2 $?

# ── the installed plugin ────────────────────────────────────────────────────
# spectra-scenario: idd-release / A released version is installed once more / the answers
inst() { OUT=$(IDD_CLAUDE_BIN="${CLAUDE_STUB:-$W/claude-stub}" python3 -I "$SCRIPT" installed --marketplace "$1" --plugin "$2" --version "$3" --commit "$4"); RC=$?; }
SHA7=0000000000000000000000000000000000000007
inst acme/shop alpha 1.3.0 $SHA7; assert_eq "installed: the version and the commit" "0 alpha|1.3.0|$SHA7" "$RC $(of ok)"
inst acme/shop alpha 1.4.0 $SHA7; assert_eq "installed: another version" "1 alpha|1.3.0|$SHA7|expected 1.4.0 $SHA7" "$RC $(of wrong)"
inst acme/shop alpha 1.3.0 "$BASE"; assert_eq "installed: another commit" "1 alpha|1.3.0|$SHA7|expected 1.3.0 $BASE" "$RC $(of wrong)"
inst acme/shop delta 1.3.0 $SHA7; assert_eq "installed: it cannot be installed" "2 delta|claude plugin install: Plugin delta@shop-market not found" "$RC $(of unknown)"
inst acme/no alpha 1.3.0 $SHA7; assert_eq "installed: the marketplace cannot be read" "2 alpha|claude plugin marketplace: no marketplace at acme/no" "$RC $(of unknown)"
CLAUDE_STUB="$W/none"; inst acme/shop alpha 1.3.0 $SHA7; assert_exit "installed: there is no claude" 2 "$RC"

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
assert_eq "no other skill calls idd-release" "" "$(grep -lE 'Skill\([^)]*idd-release' "$PLUGIN"/skills/*/SKILL.md | grep -v '/idd-release/')"
block 'Step 1:' > "$W/step1.sh"
OUT=$(CLAUDE_PLUGIN_ROOT="$PLUGIN" GHFIX="$GHFIX" IDD_GH_BIN="$W/gh-stub" bash "$W/step1.sh" 2>&1); assert_grep "Step 1: the block runs the check" "origin is no repository of GitHub" "$OUT"
for word in empty no-changelog late unmarked open ci raised not-there; do   # every kind of problem is explained
  assert_grep_re "the program prints the problem $word" "\"problem\", \"$word\"" "$(cat "$SCRIPT")"
  assert_grep "… and the skill says what to do about it" "| \`$word\` |" "$(cat "$SKILL")"
done
assert_eq "the program has no other problem" 8 "$(grep -oE '"problem", "[a-z-]+"' "$SCRIPT" | sort -u | grep -c .)"
refute_grep_re "the skill pushes and tags nothing by itself" '^ *git (push|tag)|`git (push|tag) ' "$(cat "$SKILL")"

print_summary "release-scope"
