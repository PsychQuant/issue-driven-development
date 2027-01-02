#!/usr/bin/env bash
# Test: a step that searches takes the repository's current name first (#683).
#
# After a repository is renamed or transferred, the old name keeps working for
# `gh issue view|create|list` and `gh api repos/<old>/…` (GitHub redirects), so
# nothing shows that the name in hand is stale. A search does not follow the
# redirect: `gh issue list --search` and `gh pr list --search` under the old name
# answer zero results with no error. A duplicate check then reads "none found" as
# "there is none" and a second issue is filed.
#
# Part 1 runs scripts/repo-current.py against a stub `gh` in which o/old was
# transferred to n/new. Part 2 cuts the search block out of idd-issue (Stage 2,
# Step 2a) and idd-find (Step 2) and runs it against the same stub, whose search
# answers nothing under the old name; a control runs the block without the
# current-name line and must get the empty answer. Part 3 is the closed list:
# every file that searches by repository name is either wired or named here as
# not wired, with the reason, and a file that is in neither list fails.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
HELPER="$PLUGIN/scripts/repo-current.py"
. "$PLUGIN/scripts/lib/assert-helpers.sh"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/repo-current-XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin"
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
# o/old was transferred to n/new. REST follows the redirect; a search under the old name finds nothing.
printf '%s\n' "$*" >> "$GH_LOG"
repo=""; prev=""; search=0
for a in "$@"; do
  [ "$prev" = "--repo" ] && repo="$a"
  [ "$a" = "--search" ] && search=1
  prev="$a"
done
case "${1:-} ${2:-}" in
  "api repos/o/old"|"api repos/n/new"|"api repos/N/NEW") echo '{"full_name":"n/new","default_branch":"main"}'; exit 0 ;;
  "api repos/o/same")   echo '{"full_name":"O/Same"}'; exit 0 ;;
  "api repos/o/gone")   echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
  "api repos/o/down")   echo "gh: HTTP 502: Bad Gateway" >&2; exit 1 ;;
  "api repos/o/odd")    echo '{"full_name":"not a name"}'; exit 0 ;;
  "api repos/o/list")   echo '[1,2]'; exit 0 ;;
  "api repos/o/text")   echo 'not json'; exit 0 ;;
  "search issues")      # gh search issues <query> --repo R …
    [ "$repo" = n/new ] && { echo '[{"number":7,"title":"found by search"}]'; exit 0; }
    echo 'Invalid search query "( q ) repo:'"$repo"' type:issue".' >&2; exit 1 ;;
  "issue list"|"pr list")
    if [ "$search" = 1 ] && [ "$repo" != n/new ]; then echo '[]'; exit 0; fi   # the silent zero
    echo '[{"number":7,"title":"found"}]'; exit 0 ;;
esac
echo "unexpected gh call: $*" >&2; exit 1
STUB
chmod +x "$TMP/bin/gh"
export GH_LOG="$TMP/gh.log"

cur() { # args… → stdout in $OUT, stderr in $ERR, code in $RC
  : > "$GH_LOG"
  OUT=$(PATH="$TMP/bin:$PATH" python3 -I "$HELPER" "$@" 2> "$TMP/err"); RC=$?
  ERR=$(cat "$TMP/err")
}

echo "repo-current.py"
# spec-example: repo-current-name / the three outcomes of repo-current.py
cur --repo n/new
assert_eq "a current name: printed as given, nothing on stderr" "0|n/new|" "$RC|$OUT|$ERR"
cur --repo o/same
assert_eq "a name that differs only in letter case: printed as given, nothing on stderr" "0|o/same|" "$RC|$OUT|$ERR"
cur --repo o/old
assert_eq "a transferred repository: the current name is printed" "0|n/new" "$RC|$OUT"
assert_grep "…and stderr has one ℹ line with both names" "ℹ o/old is now n/new on GitHub" "$ERR"
assert_eq "…one line" "1" "$(printf '%s\n' "$ERR" | wc -l | tr -d ' ')"
assert_eq "…read over REST, one request" "api repos/o/old" "$(cat "$GH_LOG")"
cur --repo github.com/o/old
assert_eq "a name given with its host keeps the host" "0|github.com/n/new" "$RC|$OUT"
assert_grep "…and the request goes to that host" "api repos/o/old --hostname github.com" "$(cat "$GH_LOG")"
for r in o/gone o/down o/odd o/list o/text; do
  cur --repo "$r"
  assert_eq "$r cannot be read: the name in hand is printed, exit 0" "0|$r" "$RC|$OUT"
  assert_grep "$r cannot be read: stderr has a ⚠ line that says the name was not checked" "⚠ could not read the current name of $r" "$ERR"
  assert_grep "$r cannot be read: …and what that means for a search" "a search under this name finds nothing" "$ERR"
done
cur --repo o/down
assert_grep "a failed request: gh's reason is in the warning" "HTTP 502" "$ERR"
cur --repo ""
assert_eq "an empty --repo: usage error, nothing on stdout, no request" "2||" "$RC|$OUT|$(cat "$GH_LOG")"
cur
assert_eq "no --repo: usage error, nothing on stdout" "2|" "$RC|$OUT"
cur --repo "no slash"
assert_eq "a malformed name: usage error, nothing on stdout" "2|" "$RC|$OUT"

# --- Part 2: the search blocks, as written --------------------------------------------------------
block_with() { # file needle → the first fenced bash block of the file that contains the needle
  awk -v needle="${2}" '/^```bash/{buf=""; f=1; next} f&&/^```/{if (index(buf, needle)) {printf "%s", buf; exit} f=0; next} f{buf=buf $0 "\n"}' "${1}"
}
without_line() { grep -v 'scripts/repo-current.py' ; }
run_block() { # shell-and-flags… -- block  → stdout in $OUT, stderr in $ERR
  local sh=()
  while [ "${1}" != "--" ]; do sh+=("${1}"); shift; done; shift
  : > "$GH_LOG"
  OUT=$(PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="${ROOT:-$PLUGIN}" GITHUB_REPO=o/old QUERY=q LIMIT=5 finding=f \
    "${sh[@]}" -c "${1}" 2> "$TMP/err"); RC=$?
  ERR=$(cat "$TMP/err")
}
SHELLS="bash"
[ -x /bin/bash ] && [ "$(/bin/bash -c 'printf %s "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"')" = 3.2 ] && SHELLS="bash /bin/bash"
[ "$SHELLS" = bash ] && echo "SKIP: /bin/bash is not bash 3.2 here — the 3.2 runs are the bash on PATH only" >&2

echo "idd-issue Stage 2, Step 2a"
S2A="$(block_with "$PLUGIN/skills/idd-issue/SKILL.md" '--search "$NOUN_PHRASES"')"
assert_true "the Step 2a block is extractable" '[ -n "$S2A" ]'
S2A="extract_keywords() { echo words; }"$'\n'"$S2A"
for SH in $SHELLS; do
  # spec-example: repo-current-name / a duplicate search after a transfer
  run_block "$SH" -eu -- "$S2A"
  assert_eq "[$SH -eu] Step 2a under the old name: the existing issue is found" "0|1" "$RC|$(printf '%s' "$OUT" | grep -c '"number":7')"
  assert_grep "[$SH -eu] …the search went to the current name" "issue list --repo n/new" "$(cat "$GH_LOG")"
  assert_grep "[$SH -eu] …and the person is told the name changed" "ℹ o/old is now n/new" "$ERR"
done
if command -v zsh >/dev/null 2>&1; then
  run_block zsh -f -- "$S2A"
  assert_eq "[zsh] Step 2a under the old name: the existing issue is found" "0|1" "$RC|$(printf '%s' "$OUT" | grep -c '"number":7')"
fi
run_block bash -- "$(printf '%s\n' "$S2A" | without_line)"
assert_eq "control: without the current-name line the same search answers nothing, with exit 0" "0|[]" "$RC|$OUT"
# the script cannot be run: the search still runs, under the name in hand
ROOT="$TMP/no-plugin" run_block bash -eu -- "$S2A"
assert_grep "repo-current.py missing: the search runs under the name in hand" "issue list --repo o/old" "$(cat "$GH_LOG")"
assert_eq "repo-current.py missing: the block does not stop" "0" "$RC"

echo "idd-find Step 2"
SF="$(block_with "$PLUGIN/skills/idd-find/SKILL.md" 'gh search issues "$QUERY"')"
assert_true "the idd-find search block is extractable" '[ -n "$SF" ]'
for SH in $SHELLS; do
  run_block "$SH" -- "$SF"
  assert_eq "[$SH] idd-find under the old name: both the main query and the fallback find the issue" "2" "$(printf '%s' "$OUT" | grep -c '"number":7')"
  refute_grep "[$SH] …and no query went to the old name" "--repo o/old" "$(cat "$GH_LOG")"
done
run_block bash -- "$(printf '%s\n' "$SF" | without_line)"
assert_eq "control: without the line the main query fails and the fallback answers nothing" "[]" "$OUT"

echo "idd-verify Step 0.5, input auto-detect (#803)"
AD="$(awk '/^ +b\. CUR=.*repo-current.py/{f=1} f&&/PRS=/{sub(/^ +/, ""); print; exit} f{sub(/^ +b\. /, ""); print}' "$PLUGIN/skills/idd-verify/SKILL.md")"
assert_true "the two lines are extractable" '[ "$(printf "%s\n" "$AD" | wc -l | tr -d " ")" = 2 ]'
for SH in $SHELLS; do
  # spec-example: repo-current-name / the pull request of an issue after a transfer
  run_block "$SH" -- "NUMBER=7; $AD"$'\n''printf %s "$PRS"'
  assert_grep "[$SH] the open pull request is found under the old name" '"number":7' "$OUT"
  assert_grep "[$SH] …the search went to the current name" "pr list --repo n/new" "$(cat "$GH_LOG")"
done

# --- Part 3: the closed list of files that search by repository name ----------------------------
echo "every search by repository name"
# spec-example: repo-current-name / the files that search
WIRED="skills/idd-issue/SKILL.md
skills/idd-find/SKILL.md
skills/idd-ask/SKILL.md
skills/idd-list/SKILL.md
skills/idd-reorganize/SKILL.md
skills/idd-close/SKILL.md
skills/idd-report/SKILL.md
skills/idd-verify/SKILL.md
references/pr-flow.md
references/pr-issue-matching.md
references/discussions-intake.md
references/ic-r011-checkpoint.md
references/discussion-capture.md
references/config-protocol.md
scripts/followup-ledger.py"
# not wired, each with its reason — a file is added here only with one
NOT_WIRED="references/usecase-routing.md
references/external-agent-delegation.md
references/claude-code-remote-tools.md
scripts/check-closed-without-summary.sh
scripts/repo-current.py
scripts/lib/cloud-gh.sh
scripts/lib/cloud-gh-rest.sh
scripts/lib/discussions_api.py"
#   usecase-routing, external-agent-delegation: documents that show `gh pr list --search` with no --repo (gh reads the
#     git remote). Still affected after a transfer; config-protocol.md says so. Open work, not an exemption.
#   discussions_api.py: the library builds `repo:<name> …` from the name it is given; the steps that call its
#     command line (idd-ask, discussion-capture.md) take the current name first
#   claude-code-remote-tools: the porcelain → REST table names the flag; it runs no search
#   check-closed-without-summary.sh: two comments about a search it no longer makes
#   repo-current.py: its own description of the problem
#   cloud-gh.sh, cloud-gh-rest.sh: take the flag of `gh pr list` and run no search: they read the list over REST, which follows the redirect
# a search by flag (`--search`, `gh search …`), or one that carries the name inside its query: GraphQL
# `search(query: …)`, a `repo:<name>` qualifier built from a variable, the REST `search/issues` path, and the
# Discussion reader's `search` command
# -I: text files only; __pycache__ holds compiled copies of the scripts (a run of another suite leaves them)
FOUND=$(cd "$PLUGIN" && grep -rlIE --exclude-dir=__pycache__ -- '--search|gh search (issues|prs)|search\(query:|repo:[$\{]|search/issues|idd-discussions-read\.py"? search' skills references rules scripts hooks CLAUDE.md README.md 2>/dev/null \
  | grep -v '^scripts/tests/' | sort)
for f in $FOUND; do
  if printf '%s\n' "$WIRED" | grep -qxF "$f"; then
    assert_output_grep "$f takes the current name before it searches" "scripts/repo-current.py" "$PLUGIN/$f"
  elif printf '%s\n' "$NOT_WIRED" | grep -qxF "$f"; then
    pass "$f is on the not-wired list, with its reason"
  else
    fail "$f searches by repository name and is on neither list" "wire it (scripts/repo-current.py) and add it to WIRED, or add it to NOT_WIRED with the reason"
  fi
done
for f in $WIRED $NOT_WIRED; do
  assert_true "$f is still a file that names a search (the lists hold no stale entry)" "printf '%s\n' \"\$FOUND\" | grep -qxF '$f'"
done
assert_true "the scan found files at all" '[ -n "$FOUND" ]'
# the executable call sites carry the line itself, not only a pointer
for f in skills/idd-issue/SKILL.md skills/idd-find/SKILL.md skills/idd-list/SKILL.md skills/idd-reorganize/SKILL.md \
         skills/idd-close/SKILL.md skills/idd-report/SKILL.md skills/idd-ask/SKILL.md references/pr-flow.md \
         references/pr-issue-matching.md references/discussion-capture.md; do
  assert_output_grep "$f: the line keeps the name in hand when the script prints nothing" '&& [ -n "$CUR" ] &&' "$PLUGIN/$f"
done
# spec-example: repo-current-name / a report that is already a Discussion
assert_eq "idd-report takes the current name twice: before the pull-request search and before the Discussion search" "2" \
  "$(grep -c 'scripts/repo-current.py' "$PLUGIN/skills/idd-report/SKILL.md")"
REPORT_STEP6="$(block_with "$PLUGIN/skills/idd-report/SKILL.md" '# >>> report-search')"
assert_true "idd-report Step 6: the line comes before the search, in the same block" \
  '[ "$(printf "%s\n" "$REPORT_STEP6" | grep -n "scripts/repo-current.py" | cut -d: -f1)" -lt "$(printf "%s\n" "$REPORT_STEP6" | grep -n "^# >>> report-search" | cut -d: -f1)" ]'
P="$(cat "$PLUGIN/references/config-protocol.md")"
assert_grep "config-protocol: the search without --repo is named as still affected, not as exempt" "Not wired, and still affected" "$P"
assert_grep "config-protocol: the rule has its section" "## After resolution: the repository's current name (#683)" "$P"
assert_grep "config-protocol: the list of steps is closed" "This list is closed" "$P"
assert_grep "config-protocol: the config is not rewritten" "is not written back either" "$P"

print_summary "repo-current-name (#683)"
