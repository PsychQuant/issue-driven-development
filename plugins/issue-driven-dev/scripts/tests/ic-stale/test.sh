#!/usr/bin/env bash
# ic-stale — scripts/ic-stale.py (#817): was there a fix round after the issue's newest Implementation Complete?
#
# The checklist is written once (idd-implement Step 5). A fix round after a verify adds commits, nothing posts the
# list again, and idd-close Step 0 reads the ticks of the newest one. The helper is the hint idd-close prints.
#
# The case that decides the rule: the Implementation Complete is posted BEFORE the merge, and a squash merge makes
# a commit that cites the issue AFTER it. Comparing times alone would raise the hint on every issue that went
# through a pull request, which is the same as no hint.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
W=$(git_fixture_mktemp) || exit 1
SCRIPT="$PLUGIN/scripts/ic-stale.py"
SKILL="$PLUGIN/skills/idd-close/SKILL.md"
FX="$HERE/../verify-gate/fixtures"

echo "ic-stale: the hint after idd-close Step 0"

# --- a stand-in for gh: `gh api <path> …` answers with the file named after the path -------------------------
GHFIX="$W/ghfix"
cat > "$W/gh-stub" <<'STUB'
#!/bin/sh
[ "$1" = api ] || { echo "unexpected gh call" >&2; exit 1; }
f="$GHFIX/$(printf '%s' "$2" | tr -c 'A-Za-z0-9' '_')"
[ -f "$f" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
cat "$f"
STUB
/bin/chmod u+x "$W/gh-stub"
gh_put() { printf '%s\n' "$2" > "$GHFIX/$(printf '%s' "$1" | tr -c 'A-Za-z0-9' '_')"; }
gh_reset() { rm -rf "$GHFIX"; mkdir -p "$GHFIX"; }
MERGED='pulls?state=closed&sort=created&direction=desc&per_page=100&page=1'

# comment <id> <time> <association> <kind> → one comment as JSON. kind: ic | text | pointer:<pr> | report:<fixture>
comment() {
  python3 -I - "$1" "$2" "$3" "$4" "$FX" <<'PY'
import json, sys
cid, at, assoc, kind, fx = sys.argv[1:6]
html = ""
if kind == "ic":
    body = "<!-- idd:comment type=implementation-complete -->\n## Implementation Complete\n\n**Spec**: no behaviour change\n\n### Checklist\n- [x] done " + cid
elif kind.startswith("pointer:"):
    body = "## Verify (via PR #%s)\n\nthe report is on the pull request" % kind.split(":")[1]
elif kind.startswith("report:"):
    name = kind.split(":")[1]
    body = open("%s/%s.md" % (fx, name), encoding="utf-8").read()
    html = open("%s/%s.html" % (fx, name), encoding="utf-8").read()
else:
    body = "a comment"
print(json.dumps({"id": int(cid), "created_at": at, "author_association": assoc, "body": body, "body_html": html,
                  "html_url": "https://github.com/o/r/issues/5#issuecomment-" + cid}))
PY
}
comments() { # issue or pull request number, comment JSON…
  local n="$1"; shift
  local IFS=,
  gh_put "repos/o/r/issues/$n/comments?per_page=100" "[$*]"
}
# pr <number> <created> <body> <merge commit> → one merged pull request of the list
pr() {
  printf '{"number":%s,"created_at":"%s","merged_at":"2026-03-09T00:00:00Z","body":"%s","html_url":"https://github.com/o/r/pull/%s","merge_commit_sha":"%s","head":{"ref":"idd/5-x","sha":"%040d"}}' \
    "$1" "$2" "$3" "$1" "$4" "$1"
}
# commit_at <repository> <author time> <subject> → HEAD moves; prints the commit id
commit_at() {
  printf 'x\n' >> "$1/file.txt"; git -C "$1" add -A
  GIT_AUTHOR_DATE="$2" GIT_COMMITTER_DATE="$2" git -C "$1" commit -q -m "$3"
  git -C "$1" rev-parse HEAD
}
stale() { OUT=$(GHFIX="$GHFIX" IDD_GH_BIN="$W/gh-stub" python3 -I "$SCRIPT" "$@" 2>"$W/err.txt"); RC=$?; }

C="$W/clone"; git_fixture_init "$C" -b main
git -C "$C" remote add origin https://github.com/o/r.git
commit_at "$C" 2026-03-01T10:00:00+00:00 "feat: the change (#5)" >/dev/null
IC_AT=2026-03-02T10:00:00Z

# spectra-scenario: idd-close-final-state / an orchestrated close of an issue that had a fix round / a squash merge after the Implementation Complete is not a fix round
gh_reset
gh_put "repos/o/r/issues/5" '{"created_at":"2026-02-01T00:00:00Z"}'
# an author time with an offset: git prints it the same in every version (a UTC time is `Z` in some, `+00:00` in others)
SQUASH=$(commit_at "$C" 2026-03-03T18:00:00+08:00 "feat: the change (#5) (#12)")
comments 5 "$(comment 1 2026-03-01T09:00:00Z OWNER text)" "$(comment 2 "$IC_AT" OWNER ic)" "$(comment 3 2026-03-02T12:00:00Z OWNER report:clean-empty)"
gh_put "repos/o/r/$MERGED" "[$(pr 12 2026-03-01T00:00:00Z 'Refs #5' "$SQUASH")]"
gh_put "repos/o/r/pulls/12/commits?per_page=100&page=1" '[{"sha":"1111111111111111111111111111111111111111","commit":{"author":{"date":"2026-03-01T10:00:00Z"},"message":"feat: the change (#5)"}}]'
stale --repo o/r --issue 5 --cwd "$C"
assert_exit "a squash merge after the Implementation Complete, a clean verify: exit 0" 0 "$RC"
assert_eq "...nothing after it: the merge commit and the report that passed are not a fix round" \
  "checklist staleness: nothing after the newest Implementation Complete of #5 ($IC_AT): no verify report that did not pass, no commit" "$OUT"

# the pull requests cannot be read: the commit is listed, and the line says what it may be
gh_put "repos/o/r/$MERGED" 'not json'
stale --repo o/r --issue 5 --cwd "$C"
assert_grep "the pull requests cannot be read: the hint is raised" "note: the checklist of #5 may be out of date — after its newest Implementation Complete ($IC_AT) there are:" "$OUT"
assert_grep "...the commit is named, with what it may be" "commit ${SQUASH:0:7} (2026-03-03T18:00:00+08:00): feat: the change (#5) (#12) (may be the commit a pull request was merged as: the pull requests could not be read)" "$OUT"
assert_grep "...and what was not read is on its own line" "  - (the issue's pull requests could not be read)" "$OUT"

# spectra-scenario: idd-close-final-state / an orchestrated close of an issue that had a fix round / a fix round after the Implementation Complete
# a fix round: a verify that failed, a fix commit on the pull request branch, then the squash
gh_put "repos/o/r/$MERGED" "[$(pr 12 2026-03-01T00:00:00Z 'Refs #5' "$SQUASH")]"
gh_put "repos/o/r/pulls/12/commits?per_page=100&page=1" '[
 {"sha":"1111111111111111111111111111111111111111","commit":{"author":{"date":"2026-03-01T10:00:00Z"},"message":"feat: the change (#5)"}},
 {"sha":"2222222222222222222222222222222222222222","commit":{"author":{"date":"2026-03-02T15:00:00Z"},"message":"fix: what the verify found (#5)\n\nbody"}},
 {"sha":"3333333333333333333333333333333333333333","parents":[{"sha":"a"},{"sha":"b"}],"commit":{"author":{"date":"2026-03-02T15:30:00Z"},"message":"Merge branch main into idd/5-x"}}]'
comments 5 "$(comment 2 "$IC_AT" OWNER ic)" "$(comment 3 2026-03-02T12:00:00Z OWNER report:blocking)" "$(comment 4 2026-03-02T16:00:00Z OWNER report:clean-empty)"
stale --repo o/r --issue 5 --cwd "$C"
assert_eq "a fix round: the report that did not pass and the fix commit, in that order, and nothing else (a merge commit on the branch is not listed)" \
"note: the checklist of #5 may be out of date — after its newest Implementation Complete ($IC_AT) there are:
  - verify report that did not pass (FAIL): https://github.com/o/r/issues/5#issuecomment-3 (2026-03-02T12:00:00Z)
  - commit 2222222 of PR #12 (2026-03-02T15:00:00Z): fix: what the verify found (#5)
  Step 0 read the ticks of that comment only; its items were written before the lines above." "$OUT"

# a newer Implementation Complete, posted after the fix round, is the one that counts
comments 5 "$(comment 2 "$IC_AT" OWNER ic)" "$(comment 3 2026-03-02T12:00:00Z OWNER report:blocking)" "$(comment 5 2026-03-02T17:00:00Z MEMBER ic)"
stale --repo o/r --issue 5 --cwd "$C"
assert_grep "a newer Implementation Complete after the fix round: nothing after it" "checklist staleness: nothing after the newest Implementation Complete of #5 (2026-03-02T17:00:00Z)" "$OUT"
# one posted by an account without write access does not count
comments 5 "$(comment 2 "$IC_AT" OWNER ic)" "$(comment 3 2026-03-02T12:00:00Z OWNER report:blocking)" "$(comment 5 2026-03-02T17:00:00Z NONE ic)"
stale --repo o/r --issue 5 --cwd "$C"
assert_grep "an Implementation Complete by an account without write access is not the newest" "after its newest Implementation Complete ($IC_AT)" "$OUT"

# reports: which ones are listed
comments 5 "$(comment 2 "$IC_AT" OWNER ic)" \
  "$(comment 1 2026-03-02T09:00:00Z OWNER report:blocking)" \
  "$(comment 6 2026-03-02T11:00:00Z OWNER report:inscope)" \
  "$(comment 7 2026-03-02T11:30:00Z OWNER report:no-verdict)" \
  "$(comment 8 2026-03-02T11:40:00Z NONE report:blocking)" \
  "$(comment 9 2026-03-02T11:50:00Z OWNER report:followup-only)"
gh_put "repos/o/r/pulls/12/commits?per_page=100&page=1" '[]'
stale --repo o/r --issue 5 --cwd "$C"
refute_grep "a report posted before the Implementation Complete is not listed" "issuecomment-1 " "$OUT"
assert_grep "a report with findings left to fix is listed" "https://github.com/o/r/issues/5#issuecomment-6 " "$OUT"
assert_grep "a report whose verdict cannot be read is listed as such" "verify report whose verdict could not be read: https://github.com/o/r/issues/5#issuecomment-7 " "$OUT"
refute_grep "a report by an account without write access is not listed" "issuecomment-8 " "$OUT"
refute_grep "a report that passed is not listed" "issuecomment-9 " "$OUT"

# the report is on the pull request, the issue holds the pointer
comments 5 "$(comment 2 "$IC_AT" OWNER ic)" "$(comment 3 2026-03-02T11:00:00Z OWNER pointer:12)"
comments 12 "$(comment 21 2026-03-02T11:00:00Z OWNER report:blocking)"
stale --repo o/r --issue 5 --cwd "$C"
assert_grep "a report on the pull request the issue points at is read" "verify report that did not pass (FAIL): https://github.com/o/r/issues/5#issuecomment-21 " "$OUT"
rm -f "$GHFIX/repos_o_r_issues_12_comments_per_page_100"
stale --repo o/r --issue 5 --cwd "$C"
assert_grep "the pull request's comments cannot be read: said, not dropped" "  - (the verify reports on pull request #12 could not be read)" "$OUT"
# more pull requests than the helper reads (review of PR #860): the ones it did not read are named, not passed over
comments 5 "$(comment 2 "$IC_AT" OWNER ic)" "$(comment 31 2026-03-02T11:00:00Z OWNER pointer:41)" \
  "$(comment 32 2026-03-02T11:01:00Z OWNER pointer:42)" "$(comment 33 2026-03-02T11:02:00Z OWNER pointer:43)" \
  "$(comment 34 2026-03-02T11:03:00Z OWNER pointer:44)" "$(comment 35 2026-03-02T11:04:00Z OWNER pointer:45)" \
  "$(comment 36 2026-03-02T11:05:00Z OWNER pointer:46)"
for p in 41 42 43 44 45; do comments "$p" "$(comment "$p" 2026-03-02T09:00:00Z OWNER text)"; done
comments 46 "$(comment 46 2026-03-02T11:10:00Z OWNER report:blocking)"
stale --repo o/r --issue 5 --cwd "$C"
assert_grep "a pointer after the fifth: the pull requests it did not read are said" "  - (the verify reports on pull request #46 were not read: the helper reads the first 5 pull requests the issue points to)" "$OUT"

# the direct-commit path: no pull request, the local history decides
D="$W/direct"; git_fixture_init "$D" -b main; git -C "$D" remote add origin https://github.com/o/r.git
commit_at "$D" 2026-03-01T10:00:00+00:00 "feat: the change (#5)" >/dev/null
FIX=$(commit_at "$D" 2026-03-02T15:00:00+08:00 "fix: after the verify (#5)")
commit_at "$D" 2026-03-02T16:00:00+00:00 "feat: another issue (#50)" >/dev/null
commit_at "$D" 2026-03-02T16:30:00+00:00 "feat: another repository (x/y#5)" >/dev/null
# the issue's own repository in front is the issue itself (#993)
OWN=$(commit_at "$D" 2026-03-02T16:40:00+00:00 "docs: a note (o/r#5)")
gh_put "repos/o/r/$MERGED" '[]'
comments 5 "$(comment 2 2026-03-02T06:00:00Z OWNER ic)"
stale --repo o/r --issue 5 --cwd "$D"
assert_eq "no pull request: the commits authored after it are listed (times are compared across time zones), o/r#5 among them, others are not" \
"note: the checklist of #5 may be out of date — after its newest Implementation Complete (2026-03-02T06:00:00Z) there are:
  - commit ${FIX:0:7} (2026-03-02T15:00:00+08:00): fix: after the verify (#5)
  - commit ${OWN:0:7} ($(git -C "$D" log -1 --format=%aI "$OWN")): docs: a note (o/r#5)
  Step 0 read the ticks of that comment only; its items were written before the lines above." "$OUT"
# every commit is listed on its own line, as the spec says, also past ten (review of PR #860)
for k in 01 02 03 04 05 06 07 08 09 10 11 12; do commit_at "$D" "2026-03-03T10:$k:00+00:00" "fix: round three, step $k (#5)" >/dev/null; done
stale --repo o/r --issue 5 --cwd "$D"
assert_eq "twelve more commits: fourteen lines, one for each" 14 "$(printf '%s\n' "$OUT" | grep -c '^  - commit ')"
refute_grep "...and no count in place of some of them" "more commits" "$OUT"

# spectra-scenario: idd-close-final-state / an orchestrated close of an issue that had a fix round / a squash merge that names the issue with its repository in front
# #993: the commit is found now, so the pull request it was merged as has to be found too: otherwise every such close
# would say that the checklist may be out of date
E="$W/full"; git_fixture_init "$E" -b main; git -C "$E" remote add origin https://github.com/o/r.git
FULL=$(commit_at "$E" 2026-03-03T18:00:00+08:00 "feat: the change (o/r#5) (#12)")
comments 5 "$(comment 2 "$IC_AT" OWNER ic)"
gh_put "repos/o/r/$MERGED" "[$(pr 12 2026-03-01T00:00:00Z 'Refs o/r#5' "$FULL")]"
gh_put "repos/o/r/pulls/12/commits?per_page=100&page=1" '[{"sha":"1111111111111111111111111111111111111111","commit":{"author":{"date":"2026-03-01T10:00:00Z"},"message":"feat: the change (o/r#5)"}}]'
stale --repo o/r --issue 5 --cwd "$E"
assert_eq "a squash merge and its pull request say o/r#5: it is not a fix round" \
  "checklist staleness: nothing after the newest Implementation Complete of #5 ($IC_AT): no verify report that did not pass, no commit" "$OUT"
gh_put "repos/o/r/pulls/12/commits?per_page=100&page=1" '[{"sha":"2222222222222222222222222222222222222222","commit":{"author":{"date":"2026-03-02T15:00:00Z"},"message":"fix: what the verify found (o/r#5)"}}]'
stale --repo o/r --issue 5 --cwd "$E"
assert_grep "...a commit of that pull request after the checklist is listed" "  - commit 2222222 of PR #12 (2026-03-02T15:00:00Z): fix: what the verify found (o/r#5)" "$OUT"
gh_put "repos/o/r/$MERGED" "[$(pr 12 2026-03-01T00:00:00Z 'Refs x/y#5' "$FULL")]"
stale --repo o/r --issue 5 --cwd "$E"
assert_grep "...a pull request that says x/y#5 is not the issue's: the commit is listed (control)" "  - commit ${FULL:0:7} (2026-03-03T18:00:00+08:00): feat: the change (o/r#5) (#12)" "$OUT"

# nothing to compare with, and nothing readable
comments 5 "$(comment 1 2026-03-01T09:00:00Z OWNER text)"
stale --repo o/r --issue 5 --cwd "$D"
assert_eq "no Implementation Complete: said, not checked" "checklist staleness: #5 has no Implementation Complete — not checked" "$OUT"
gh_reset
stale --repo o/r --issue 5 --cwd "$D"
assert_exit "the comments cannot be read: exit 0" 0 "$RC"
assert_eq "the comments cannot be read: said" "note: checklist staleness of #5 could not be checked (the comments of #5 could not be read)" "$OUT"

echo "ic-stale: usage"
for args in "" "--repo o/r --issue 5" "--repo o/r --issue x --cwd $D" "--repo o/r --issue 5 --cwd $D/none" "--repo bad --issue 5 --cwd $D" "--repo o/r --issue 5 --cwd $D --more x"; do
  # shellcheck disable=SC2086
  stale $args
  assert_exit "usage error [$args] → exit 2" 2 "$RC"
  assert_eq "...nothing on stdout" "" "$OUT"
done

echo "ic-stale: the block of idd-close, as written"
assert_eq "one '# >>> checklist-staleness' line in the skill" 1 "$(grep -c '^# >>> checklist-staleness$' "$SKILL")"
awk '/^# <<< checklist-staleness$/{f=0} f{print} /^# >>> checklist-staleness$/{f=1}' "$SKILL" > "$W/block-raw.sh"
require "the block is not empty" test -s "$W/block-raw.sh"
# The block carries its own values (#414): the placeholders are filled in, as the person running the close does.
sed -e "s|'<N>'|'5'|" -e "s|'<OWNER/REPO>'|'o/r'|" -e "s|'<CWD>'|'$D'|" "$W/block-raw.sh" > "$W/block.sh"
mkdir -p "$W/no-plugin/scripts"; cp "$PLUGIN/scripts/block-values.py" "$W/no-plugin/scripts/"   # an older plugin: no ic-stale.py
gh_put "repos/o/r/issues/5" '{"created_at":"2026-02-01T00:00:00Z"}'
gh_put "repos/o/r/$MERGED" '[]'
comments 5 "$(comment 2 2026-03-02T06:00:00Z OWNER ic)"
SHELLS=("$BASH")
if command -v zsh >/dev/null 2>&1; then SHELLS+=("$(command -v zsh)"); fi
for shell in "${SHELLS[@]}"; do
  norc=""; case "$shell" in */zsh) norc=-f ;; esac
  # shellcheck disable=SC2086
  OUT=$(cd "$D" && env GHFIX="$GHFIX" IDD_GH_BIN="$W/gh-stub" CLAUDE_PLUGIN_ROOT="$PLUGIN" "$shell" $norc "$W/block-raw.sh" 2>&1); RC=$?
  assert_exit "${shell##*/}: the block as written, values not filled in, stops" 1 "$RC"
  refute_grep "${shell##*/}: ...before the helper runs" "checklist" "$OUT"
  # shellcheck disable=SC2086
  OUT=$(cd "$D" && env GHFIX="$GHFIX" IDD_GH_BIN="$W/gh-stub" CLAUDE_PLUGIN_ROOT="$PLUGIN" "$shell" $norc "$W/block.sh" 2>&1); RC=$?
  assert_exit "${shell##*/}: the block ends with status 0" 0 "$RC"
  assert_grep "${shell##*/}: the block prints the hint" "note: the checklist of #5 may be out of date" "$OUT"
  OUT=$(cd "$D" && env CLAUDE_PLUGIN_ROOT="$W/no-plugin" "$shell" $norc "$W/block.sh" 2>/dev/null); RC=$?
  assert_exit "${shell##*/}: a helper that does not run does not stop the close" 0 "$RC"
  assert_grep "${shell##*/}: ...and the block says that nothing was checked" "could not be checked" "$OUT"
done

print_summary "ic-stale"
exit $?
