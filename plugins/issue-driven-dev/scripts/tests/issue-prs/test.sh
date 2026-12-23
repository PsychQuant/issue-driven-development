#!/usr/bin/env bash
# issue-prs — scripts/issue-prs.py and scripts/lib/issueprs.py (#813): the pull requests of an issue in the
# repository `origin` names, when that is another repository than the one the issue lives in.
#
# idd-close Step 1.5, 1.55 and 4.5 asked only the issue's repository. With a separate code repository the pull
# request is opened there and cites the issue as OWNER/REPO#N: Step 1.5 passed with it still open, Step 1.55 said
# "no merged PR", Step 4.5 fell back to the commits. The suite also runs the lines Step 1.5 adds, as written.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
W=$(git_fixture_mktemp) || exit 1
SCRIPT="$PLUGIN/scripts/issue-prs.py"
SKILL="$PLUGIN/skills/idd-close/SKILL.md"
TAB="$(printf '\t')"

echo "issue-prs: the pull requests of origin's repository"

# --- a stand-in for gh: `gh api <path> …` answers with the file named after the path -------------------------
GHFIX="$W/ghfix"
cat > "$W/gh-stub" <<'STUB'
#!/bin/sh
[ "$1" = api ] || { echo "unexpected gh call" >&2; exit 1; }
printf '%s\n' "$2" >> "$GHFIX/calls.log"
f="$GHFIX/$(printf '%s' "$2" | tr -c 'A-Za-z0-9' '_')"
[ -f "$f" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
cat "$f"
STUB
/bin/chmod u+x "$W/gh-stub"
gh_put() { printf '%s\n' "$2" > "$GHFIX/$(printf '%s' "$1" | tr -c 'A-Za-z0-9' '_')"; }
gh_reset() { rm -rf "$GHFIX"; mkdir -p "$GHFIX"; }
calls() { grep -c -- "$1" "$GHFIX/calls.log" 2>/dev/null || true; }
list() { printf 'pulls?state=%s&sort=created&direction=desc&per_page=100&page=%s' "$1" "${2:-1}"; }
# pr <number> <created> <body> [merged_at JSON] → one pull request of a list
pr() {
  printf '{"number":%s,"created_at":"%s","merged_at":%s,"body":"%s","html_url":"https://github.com/code/r/pull/%s","merge_commit_sha":"%040d","head":{"ref":"idd/7-x","sha":"%040d"}}' \
    "$1" "$2" "${4:-null}" "$3" "$1" "$((900 + $1))" "$1"
}
sha() { printf '%040d' "$1"; }

N=0
clone() { # origin URL (or -) → DIR
  N=$((N + 1)); DIR="$W/c$N"; git_fixture_init "$DIR" -b main
  [ "$1" = - ] || git -C "$DIR" remote add origin "$1"
}
prs() { OUT=$(GHFIX="$GHFIX" IDD_GH_BIN="$W/gh-stub" python3 -I "$SCRIPT" "$@" 2>"$W/err.txt"); RC=$?; }
rows() { printf '%s\n' "$OUT" | awk -F'\t' -v k="$1" '$1 == k { sub(/^[^\t]*\t/, ""); print }'; }

# spec-example: idd-close-merge-completeness / the pull requests of origin's repository
gh_reset
gh_put "repos/x/issues/issues/7" '{"created_at":"2026-01-10T00:00:00Z"}'

# origin is the issue's repository, or cannot be read: nothing more, and GitHub is not asked
clone https://github.com/x/issues.git
prs --cwd "$DIR" --repo x/issues --issue 7 --state open
assert_eq "origin is the issue's repository → status same, nothing else" "status${TAB}same" "$OUT"
clone -
prs --cwd "$DIR" --repo x/issues --issue 7 --state open
assert_eq "no origin → status unknown, nothing else" "status${TAB}unknown" "$OUT"
assert_eq "...GitHub was not asked for either" "no" "$([ -e "$GHFIX/calls.log" ] && echo yes || echo no)"

# a separate code repository: only the full form of the reference counts there
clone https://github.com/code/r.git; CODE="$DIR"
gh_put "repos/code/r/$(list open)" "[
  $(pr 31 2026-01-20T00:00:00Z 'Refs x/issues#7'),
  $(pr 30 2026-01-19T00:00:00Z 'see X/Issues#7 for the background'),
  $(pr 29 2026-01-18T00:00:00Z 'Refs #7'),
  $(pr 28 2026-01-17T00:00:00Z 'Refs x/issues#70 and other/x/issues#7 and x/issues-old#7'),
  $(pr 27 2026-01-01T00:00:00Z 'Refs x/issues#7')]"
gh_put "repos/code/r/pulls/31" '{"mergeable":false}'
gh_put "repos/code/r/pulls/30" '{"mergeable":true}'
prs --cwd "$CODE" --repo x/issues --issue 7 --state open
assert_exit "a separate code repository: exit 0" 0 "$RC"
assert_eq "...status checked" "checked" "$(rows status)"
assert_eq "...the two pull requests that cite x/issues#7 (letter case aside), with head, URL, kind and mergeable" \
"code/r#30${TAB}$(sha 30)${TAB}https://github.com/code/r/pull/30${TAB}idd/7-x${TAB}mentions${TAB}MERGEABLE
code/r#31${TAB}$(sha 31)${TAB}https://github.com/code/r/pull/31${TAB}idd/7-x${TAB}declared${TAB}CONFLICTING" "$(rows pr)"
assert_eq "...one sentence names where it looked and what it found" \
  "origin of this clone is code/r, not x/issues — 2 open pull requests there cite x/issues#7: code/r#30, code/r#31" "$(rows say)"
refute_grep "...a bare #7 there is that repository's own number" "code/r#29" "$OUT"
refute_grep "...#70, a longer owner and a longer repository name are other references" "code/r#28" "$OUT"
refute_grep "...a pull request created before the issue is not one of its" "code/r#27" "$OUT"

# merged: only merged ones, no mergeable column
gh_put "repos/code/r/$(list closed)" "[
  $(pr 41 2026-01-21T00:00:00Z 'Closes x/issues#7' '"2026-01-22T00:00:00Z"'),
  $(pr 40 2026-01-20T00:00:00Z 'Closes x/issues#7')]"
prs --cwd "$CODE" --repo x/issues --issue 7 --state merged
assert_eq "merged: the one that was merged; a closed, unmerged one is not listed" \
  "code/r#41${TAB}$(sha 41)${TAB}https://github.com/code/r/pull/41${TAB}idd/7-x${TAB}declared${TAB}-" "$(rows pr)"
assert_eq "...the sentence, singular" "origin of this clone is code/r, not x/issues — 1 merged pull request there cites x/issues#7: code/r#41" "$(rows say)"

# none found is an answer, and is said
gh_put "repos/code/r/$(list closed)" '[]'
prs --cwd "$CODE" --repo x/issues --issue 7 --state merged
assert_eq "none found: status checked, no pr row, and the sentence says none" \
  "status${TAB}checked
say${TAB}origin of this clone is code/r, not x/issues — 0 merged pull requests there cite x/issues#7" "$OUT"

# a fork of the issue's repository, and an unrelated clone used with --repo: bare numbers there never match
clone https://github.com/someone/issues.git
gh_put "repos/someone/issues/$(list open)" "[$(pr 7 2026-01-20T00:00:00Z 'Refs #7'),$(pr 8 2026-01-21T00:00:00Z 'Fixes #7')]"
prs --cwd "$DIR" --repo x/issues --issue 7 --state open
assert_eq "a fork: its own #7 is not the issue → checked, no pr row" "checked${TAB}" "$(rows status)${TAB}$(rows pr)"
clone https://github.com/else/tool.git
gh_put "repos/else/tool/$(list open)" "[$(pr 7 2026-01-20T00:00:00Z 'Closes #7')]"
prs --cwd "$DIR" --repo x/issues --issue 7 --state open
assert_eq "an unrelated clone used with --repo: no pr row" "checked${TAB}" "$(rows status)${TAB}$(rows pr)"

# what could not be looked at is said, never read as "none"
clone https://gitlab.example.test/code/r.git
prs --cwd "$DIR" --repo x/issues --issue 7 --state open
assert_eq "origin on another host: not looked at, and said" \
  "status${TAB}not-github
say${TAB}the pull requests of origin (gitlab.example.test/code/r) were not looked at: it is not a repository on github.com" "$OUT"
clone https://user:secret-token@github.com/gone/r.git
prs --cwd "$DIR" --repo x/issues --issue 7 --state open
assert_eq "GitHub does not answer for origin: status unread" "unread" "$(rows status)"
assert_grep "...and the sentence says its pull requests were not looked at" "the pull requests of origin (gone/r) were not looked at: " "$(rows say)"
refute_grep "...a credential in the URL is not printed" "secret-token" "$OUT$(cat "$W/err.txt")"
gh_put "repos/gone/r/$(list open)" '{"message":"not a list"}'
prs --cwd "$DIR" --repo x/issues --issue 7 --state open
assert_eq "a list that is not a list: status unread" "unread" "$(rows status)"
rm -f "$GHFIX/repos_x_issues_issues_7"
prs --cwd "$CODE" --repo x/issues --issue 7 --state open
assert_eq "the issue's creation time cannot be read: status unread, not checked" "unread" "$(rows status)"
gh_put "repos/x/issues/issues/7" '{"created_at":"2026-01-10T00:00:00Z"}'

# reading stops at the first pull request created before the issue; a list that never ends is cut
clone https://github.com/big/r.git; BIG="$DIR"
python3 -I - "$GHFIX" <<'PY'
import json, re, sys
fix = sys.argv[1]
def put(path, data):
    open(fix + "/" + re.sub(r"[^A-Za-z0-9]", "_", path), "w").write(json.dumps(data))
def one(n, created, body=""):
    return {"number": n, "created_at": created, "merged_at": None, "body": body, "html_url": "u", "merge_commit_sha": None,
            "head": {"ref": "b", "sha": "%040d" % n}}
# page 1: 100 pull requests after the issue; page 2 starts with one created before it
put("repos/big/r/pulls?state=open&sort=created&direction=desc&per_page=100&page=1", [one(1000 - i, "2026-02-01T00:00:00Z") for i in range(100)])
put("repos/big/r/pulls?state=open&sort=created&direction=desc&per_page=100&page=2",
    [one(800, "2026-01-11T00:00:00Z", "Refs x/issues#7"), one(799, "2026-01-01T00:00:00Z", "Refs x/issues#7")] + [one(700 - i, "2025-12-01T00:00:00Z") for i in range(98)])
# an endless list: every page is full and newer than the issue
for page in range(1, 12):
    put("repos/endless/r/pulls?state=open&sort=created&direction=desc&per_page=100&page=%d" % page,
        [one(5000 - page * 100 - i, "2026-02-01T00:00:00Z", "Refs x/issues#7" if (page, i) == (3, 0) else "") for i in range(100)])
PY
gh_put "repos/big/r/pulls/800" '{"mergeable":null}'
prs --cwd "$BIG" --repo x/issues --issue 7 --state open
assert_eq "the second page is read; the pull request before the issue ends the reading" "checked${TAB}big/r#800" "$(rows status)${TAB}$(rows pr | cut -f1)"
assert_eq "...a mergeable that GitHub has not computed is UNKNOWN" "UNKNOWN" "$(rows pr | cut -f6)"
assert_eq "...and no third page is asked for" "0" "$(calls 'page=3')"
clone https://github.com/endless/r.git
gh_put "repos/endless/r/pulls/4700" '{"mergeable":true}'
prs --cwd "$DIR" --repo x/issues --issue 7 --state open
assert_eq "a list still running after ten pages: status cut, with what was found" "cut${TAB}endless/r#4700" "$(rows status)${TAB}$(rows pr | cut -f1)"
assert_grep "...and the sentence says the list was not read whole" "its pull requests were not read whole; 1 open pull request there cites x/issues#7 among those read" "$(rows say)"
assert_eq "...ten pages, not an eleventh" "0" "$(calls 'page=11')"

echo "issue-prs: usage"
for args in "" "--cwd $CODE --repo x/issues --issue 7" "--cwd $CODE --repo x/issues --issue 7 --state closed" "--cwd $CODE --repo x/issues --issue 0 --state open" "--cwd $CODE/none --repo x/issues --issue 7 --state open" "--cwd $CODE --repo bad --issue 7 --state open" "--cwd $CODE --cwd $CODE --repo x/issues --issue 7 --state open"; do
  # shellcheck disable=SC2086
  prs $args
  assert_exit "usage error [$args] → exit 2" 2 "$RC"
  assert_eq "...nothing on stdout" "" "$OUT"
done

echo "issue-prs: the lines idd-close Step 1.5 adds, as written"
# spec-example: idd-close-merge-completeness / Step 1.5 counts the open pull requests of origin's repository
# spectra-scenario: idd-existing-work-lookup / Close with an open PR that only mentions the issue
# The filter of Step 1.5, as written: E1 and E2 of the issue's own repository block; an entry of the code repository (#861)
# is left to issue-prs.py, which reads the same pull request and names its repository.
FILTER=$(sed -n "s/^ *'\(\[\.issues\[\$n\]\.evidence\[\] | select(.*headRefName: \.head}\]\)')$/\1/p" "$SKILL")
require "the filter of Step 1.5 is found" test -n "$FILTER"
assert_eq "Step 1.5 takes E1 and E2 of the issue's repository, and no entry of the code repository" "[3,4]" \
  "$(printf '%s' '{"issues":{"7":{"evidence":[{"kind":"E1","pr":3},{"kind":"E2","pr":4},{"kind":"E4","branch":"idd/7"},{"kind":"E1","pr":9,"repo":"o/app"}]}}}' \
     | jq -c --arg n 7 "$FILTER | map(.number)")"
assert_eq "one '# >>> origin-open-prs' line in the skill" 1 "$(grep -c '^# >>> origin-open-prs$' "$SKILL")"
awk '/^# <<< origin-open-prs$/{f=0} f{print} /^# >>> origin-open-prs$/{f=1}' "$SKILL" > "$W/block.sh"
require "the block is not empty" test -s "$W/block.sh"
printf '%s\n' 'printf "OPEN_PRS=%s\n" "$OPEN_PRS"' >> "$W/block.sh"
gh_put "repos/code/r/$(list open)" "[$(pr 31 2026-01-20T00:00:00Z 'Refs x/issues#7')]"
SHELLS=("$BASH")
if command -v zsh >/dev/null 2>&1; then SHELLS+=("$(command -v zsh)"); fi
block() { # shell, directory, OPEN_PRS before the block, [VAR=value…] → OUT
  local shell="$1" dir="$2" before="$3" norc=""; shift 3
  case "$shell" in */zsh) norc=-f ;; esac
  # shellcheck disable=SC2086
  OUT=$(cd "$dir" && env GHFIX="$GHFIX" IDD_GH_BIN="$W/gh-stub" CLAUDE_PLUGIN_ROOT="$PLUGIN" GITHUB_REPO=x/issues NUMBER=7 \
        OPEN_PRS="$before" "$@" "$shell" $norc "$W/block.sh" 2>&1)
}
for shell in "${SHELLS[@]}"; do
  s="${shell##*/}"
  block "$shell" "$CODE" '[{"number":3,"url":"https://github.com/x/issues/pull/3","headRefName":"a","mergeable":"MERGEABLE"}]'
  assert_grep "$s: the sentence is printed under the step's name" "Step 1.5: origin of this clone is code/r, not x/issues — 1 open pull request there cites x/issues#7: code/r#31" "$OUT"
  assert_eq "$s: the pull request of origin's repository joins the ones of the issue's repository" \
    '3 MERGEABLE https://github.com/x/issues/pull/3|code/r#31 CONFLICTING https://github.com/code/r/pull/31' \
    "$(printf '%s\n' "$OUT" | sed -n 's/^OPEN_PRS=//p' | jq -r '[.[] | "\(.number) \(.mergeable) \(.url)"] | join("|")')"
  HAVE='[{"number":3,"url":"https://github.com/x/issues/pull/3","headRefName":"a","mergeable":"MERGEABLE"}]'
  block "$shell" "$CODE" "$HAVE" NUMBER=8
  assert_grep "$s: the issue cannot be read for origin's lookup → said, not passed over" "Step 1.5: the pull requests of origin (code/r) were not looked at: " "$OUT"
  assert_eq "$s: ...and the open pull request already found still holds the gate" "3" "$(printf '%s\n' "$OUT" | sed -n 's/^OPEN_PRS=//p' | jq -r '[.[].number] | join(",")')"
  block "$shell" "$CODE" "$HAVE" CLAUDE_PLUGIN_ROOT="$W/no-plugin"
  assert_grep "$s: the helper does not run → said" "Step 1.5: the pull requests of origin were not looked at (the helper did not run)" "$OUT"
  assert_eq "$s: ...and the open pull request already found still holds the gate" "3" "$(printf '%s\n' "$OUT" | sed -n 's/^OPEN_PRS=//p' | jq -r '[.[].number] | join(",")')"
  clone https://github.com/x/issues.git
  block "$shell" "$DIR" '[]'
  refute_grep "$s: origin is the issue's repository → nothing is said" "Step 1.5:" "$OUT"
done

# The fence rule of a declaration is the one of lib/issuerefs.py (review of PR #860): a fence closes only at a run of the
# same character, at least as long. A `Refs #7` inside a four-backtick example that holds a three-backtick line, or
# inside a backtick fence that a tilde line does not close, is a mention, not a declaration.
fence_case() { # expected (True|False), body
  python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import issueprs; print(issueprs.declares(sys.argv[2], issueprs.reference(7)))' \
    "$HERE/../../lib" "$2"; }
F3='```'; F4='````'; T3='~~~'
assert_eq "a Refs line after a three-backtick line inside a four-backtick fence is not a declaration" False \
  "$(fence_case False "$(printf '%s\n' "$F4" "$F3" 'Refs #7' "$F3" "$F4")")"
assert_eq "a Refs line after a tilde line inside a backtick fence is not a declaration" False \
  "$(fence_case False "$(printf '%s\n' "$F3" "$T3" 'Refs #7' "$F3")")"
assert_eq "a Refs line after a fence closed by a longer run is a declaration" True \
  "$(fence_case True "$(printf '%s\n' "$F3" 'example' "$F4" 'Refs #7')")"
assert_eq "a Refs line outside any fence is a declaration (control)" True "$(fence_case True 'Refs #7')"

print_summary "issue-prs"
exit $?
