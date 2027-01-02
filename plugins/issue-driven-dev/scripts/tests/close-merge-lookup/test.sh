#!/usr/bin/env bash
# close-merge-lookup — idd-close Step 1.55 as the skill writes it (#375).
#
# The step looks up the merged pull requests that mention the issue and hands
# each head commit to check-merge-completeness.sh. From 2026-08-15 its jq filter
# carried a doubled backslash (`#\\($n)`): jq failed, the lookup came back empty,
# and the step printed "no merged PR / feature branch … direct-commit path" for
# an issue that had a merged pull request. No suite ran the block.
#
# The skill marks the block with `# >>> merge-completeness` and
# `# <<< merge-completeness`; this suite runs that text as written, under bash
# and zsh (the shell of Claude Code's Bash tool), against a stand-in `gh` and a
# real origin and clone. The test supplies only what earlier steps assign
# (NUMBER, GITHUB_REPO, CWD, CLAUDE_PLUGIN_ROOT); everything else the block
# assigns itself.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-close/SKILL.md"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1
BLOCK="$WORK/block.sh"

echo "close-merge-lookup: idd-close Step 1.55"

assert_eq "one '# >>> merge-completeness' line in the skill" 1 "$(grep -c '^# >>> merge-completeness$' "$SKILL")"
assert_eq "one '# <<< merge-completeness' line in the skill" 1 "$(grep -c '^# <<< merge-completeness$' "$SKILL")"
awk '/^# <<< merge-completeness$/{f=0} f{print} /^# >>> merge-completeness$/{f=1}' "$SKILL" > "$BLOCK"
require "the block is not empty" test -s "$BLOCK"
refute  "the jq filter has no doubled backslash before the issue number (#375)" grep -qF '#\\($n)' "$BLOCK"
# the block may read only what an earlier step assigns
refute  "the block assigns ISSUE_CREATED_AT itself, not in a comment" grep -qE '^[[:space:]]*#[[:space:]]*ISSUE_CREATED_AT=' "$BLOCK"

# --- a real origin and clone --------------------------------------------------
# origin: main holds the squash of idd/353-x; idd/777-y never landed.
O="$WORK/o/r.git"; C="$WORK/clone"
git_fixture_init "$O" --bare -b main
git_fixture_init "$C" -b main
git -C "$C" remote add origin "$O"
echo base > "$C/base.txt"; git -C "$C" add -A; git -C "$C" commit -q -m base; git -C "$C" push -q origin main
git -C "$C" checkout -q -b idd/353-x
echo a > "$C/a.txt"; git -C "$C" add -A; git -C "$C" commit -q -m "feat: a (#353)"
HEAD_OK=$(git -C "$C" rev-parse HEAD)
git -C "$C" checkout -q main
git -C "$C" merge -q --squash idd/353-x; git -C "$C" commit -q -m "feat: a (#353) (#400)"; git -C "$C" push -q origin main
git -C "$C" branch -q -D idd/353-x                      # the head branch is gone after the merge, as on GitHub
git -C "$C" checkout -q -b idd/777-y HEAD~1
echo b > "$C/b.txt"; git -C "$C" add -A; git -C "$C" commit -q -m "feat: b (#777)"
HEAD_ORPHAN=$(git -C "$C" rev-parse HEAD)
git -C "$C" checkout -q main; git -C "$C" branch -q -D idd/777-y
MAIN_TIP=$(git -C "$O" rev-parse main)     # the baseline is the commit the fetch returned, not a tracking ref

# --- stand-ins ----------------------------------------------------------------
# The plugin root the block sees: the real scripts, with check-merge-completeness.sh
# wrapped so that the head commit it was given is on record.
ROOT="$WORK/plugin"; mkdir -p "$ROOT/scripts"
for f in "$PLUGIN"/scripts/*; do
  [ "${f##*/}" = check-merge-completeness.sh ] || ln -s "$f" "$ROOT/scripts/${f##*/}"
done
cat > "$ROOT/scripts/check-merge-completeness.sh" <<WRAP
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "\$HELPER_LOG"
exec bash "$PLUGIN/scripts/check-merge-completeness.sh" "\$@"
WRAP

STUB="$WORK/bin"; mkdir -p "$STUB"
cat > "$STUB/gh" <<'GH'
#!/usr/bin/env bash
# The calls Step 1.55 makes. Anything else fails, as an unknown gh command does.
printf '%s\n' "$*" >> "$GH_LOG"
case "$1 $2" in
  # issue-prs.py (#813): the issue's creation time, and the pull requests of origin's repository (o/r in test mode)
  "api repos/x/issues/issues/"*) printf '{"created_at": "%s"}\n' "$GH_ISSUE_CREATED" ;;
  "api repos/o/r/pulls?"*)       [ -n "${GH_ORIGIN_PRS:-}" ] || { echo "gh: HTTP 404" >&2; exit 1; }; cat "$GH_ORIGIN_PRS" ;;
  "api repos/"*)  printf '{"full_name": "%s"}\n' "${2#repos/}" ;;        # repo-current.py: the name is current
  "issue view")   [ "${GH_ISSUE_FAIL:-0}" = 1 ] && exit 1; printf '%s\n' "$GH_ISSUE_CREATED" ;;
  "pr list")      [ "${GH_PRS_FAIL:-0}" = 1 ] && { echo "gh: HTTP 502" >&2; exit 1; }
                  # as gh does: at most --limit entries, 30 without the flag, cut BEFORE any filter of the caller
                  lim=30; prev=""; for a in "$@"; do [ "$prev" = "--limit" ] && lim="$a"; prev="$a"; done
                  jq -c --argjson n "$lim" '.[:$n]' "$GH_PRS" 2>/dev/null || cat "$GH_PRS" ;;
  "repo view")    [ "${GH_VIEW_FAIL:-0}" = 1 ] && exit 1; printf '%s\n' "${GH_DEFAULT-main}" ;;
  *) echo "unknown gh call: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$STUB/gh"

prs() { printf '%s' "$1" > "$WORK/prs.json"; }
# run <shell> <issue> — runs the block; out.txt / err.txt / helper.log / gh.log hold what happened
run() {
  local f=""; [ "$1" = zsh ] && f=-f   # zsh -f: without it zsh reads ~/.zshenv, which can put the real gh before the stub
  : > "$WORK/gh.log"; : > "$WORK/helper.log"
  ( cd "$C" && PATH="$STUB:$PATH" IDD_GH_BIN="$STUB/gh" GH_LOG="$WORK/gh.log" HELPER_LOG="$WORK/helper.log" \
      GH_PRS="$WORK/prs.json" GH_ISSUE_CREATED="${ISSUE_CREATED:-2026-01-01T00:00:00Z}" \
      GH_PRS_FAIL="${PRS_FAIL:-0}" GH_ISSUE_FAIL="${ISSUE_FAIL:-0}" GH_VIEW_FAIL="${VIEW_FAIL:-0}" GH_DEFAULT="${GH_DEFAULT-main}" \
      IDD_CLOSE_STAGE_TEST="${STAGE:-0}" GH_ORIGIN_PRS="${ORIGIN_PRS:-}" \
      NUMBER="$2" GITHUB_REPO="${REPO:-o/r}" CWD="$C" CLAUDE_PLUGIN_ROOT="$ROOT" "$1" $f "$BLOCK" ) > "$WORK/out.txt" 2> "$WORK/err.txt"
}
out() { cat "$WORK/out.txt"; }
helper_calls() { grep -c . "$WORK/helper.log" 2>/dev/null || true; }

# zsh is required, as in the other suites that run skill blocks (tests.yml installs it).
SHELLS="bash zsh"
require "zsh is installed (the block is checked under bash and zsh)" command -v zsh
command -v zsh >/dev/null 2>&1 || SHELLS="bash"

# spec-example: idd-close-merge-completeness / the three results of the lookup
NO_PR='no merged PR / feature branch'
for sh in $SHELLS; do
  # (a) one merged pull request whose body has #N: the helper gets its head commit
  prs "[{\"number\":400,\"body\":\"Refs #353\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"}]"
  run "$sh" 353
  assert_grep "$sh: one merged PR mentions #353 → the helper gets that PR's head commit" "--branch $HEAD_OK --baseline $MAIN_TIP" "$(cat "$WORK/helper.log")"
  refute_grep "$sh: ...the step does not say there is no merged PR" "$NO_PR" "$(out)"
  refute_grep "$sh: ...and jq prints no error" "jq: error" "$(cat "$WORK/err.txt")"
  refute_grep "$sh: ...and a branch whose content landed is not reported" "Merge-completeness:" "$(out)"

  # (b) the body has only owner/repo#N, or #N0: not this issue's pull request
  prs "[{\"number\":401,\"body\":\"see other/repo#353 and #3530\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"}]"
  run "$sh" 353
  assert_grep "$sh: only owner/repo#353 and #3530 in the body → no merged PR for #353" "$NO_PR" "$(out)"
  assert_eq   "$sh: ...and the helper is not called" 0 "$(helper_calls)"

  # a pull request created before the issue cannot be its branch (#305)
  prs "[{\"number\":402,\"body\":\"Refs #353\",\"createdAt\":\"2025-12-01T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"}]"
  run "$sh" 353
  assert_grep "$sh: a PR created before the issue is not its branch" "$NO_PR" "$(out)"

  # (c) no merged pull request and no local idd/N-* branch
  prs '[]'
  run "$sh" 353
  assert_grep "$sh: no merged PR, no local branch → the direct-commit note" "$NO_PR" "$(out)"
  assert_eq   "$sh: ...and the helper is not called" 0 "$(helper_calls)"

  # (c2) no merged pull request, and a local branch: the helper gets it. idd/778 has no slug: the title had no ASCII
  # letter or digit (#935); idd/7780-z is another issue's
  # spectra-scenario: idd-close-merge-completeness / the local branch has no slug
  for b in idd/778 idd/778-z; do
    git -C "$C" branch idd/7780-z main; git -C "$C" branch "$b" "$HEAD_ORPHAN"
    run "$sh" 778
    refute_grep "$sh: a local $b → the step does not say there is no branch" "$NO_PR" "$(out)"
    assert_grep "$sh: ...and the helper gets that branch" "--branch $b " "$(cat "$WORK/helper.log")"
    git -C "$C" branch -q -D "$b" idd/7780-z
  done
  # several local branches: every one is checked. idd/778 is empty (idd-worktree.sh makes it when gh is not available)
  # and comes first; the commit that never landed is on the other one
  # spectra-scenario: idd-close-merge-completeness / an empty local branch beside one with work
  git -C "$C" branch idd/778 main; git -C "$C" branch idd/778-z "$HEAD_ORPHAN"
  run "$sh" 778
  assert_eq   "$sh: two local branches → the helper runs once for each" 2 "$(helper_calls)"
  assert_grep "$sh: ...the step names them, and does not call them pull requests" "Step 1.55: 2 branches are named after #778 — each one is checked: branch:idd/778 branch:idd/778-z" "$(out)"
  refute_grep "$sh: ...nor speaks of pull requests" "merged pull requests mention" "$(out)"
  assert_grep "$sh: ...the commit that never landed is reported, with its branch" "did NOT land in origin/main — local branch idd/778-z:" "$(out)"
  refute_grep "$sh: ...and the empty one is not" "local branch idd/778:" "$(out)"
  git -C "$C" branch -q -D idd/778 idd/778-z

  # (d) the pull request's head holds a commit that never reached main
  prs "[{\"number\":410,\"body\":\"Refs #777\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"$HEAD_ORPHAN\"}]"
  run "$sh" 777
  assert_grep "$sh: a head commit that never landed → the warning" "Merge-completeness: commits on the issue branch did NOT land in origin/main — PR #410:" "$(out)"
  assert_grep "$sh: ...naming the commit" "feat: b (#777)" "$(out)"

  # (e) the lookup itself fails: that is not "no merged PR"
  prs '[]'
  PRS_FAIL=1 run "$sh" 353
  refute_grep "$sh: gh pr list fails → the step does not say there is no merged PR" "$NO_PR" "$(out)"
  assert_grep "$sh: ...it says the lookup failed and nothing was verified" "could not look up the merged pull requests for #353" "$(out)"
  assert_grep "$sh: ...and that the close continues" "close continues" "$(out)"
  prs 'not json'
  run "$sh" 353
  refute_grep "$sh: gh prints something that is not JSON → not 'no merged PR'" "$NO_PR" "$(out)"
  assert_grep "$sh: ...the lookup-failed note" "could not look up the merged pull requests for #353" "$(out)"
  prs "[{\"number\":400,\"body\":\"Refs #353\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"}]"
  ISSUE_FAIL=1 run "$sh" 353
  refute_grep "$sh: the issue's creation time cannot be read → not 'no merged PR'" "$NO_PR" "$(out)"
  assert_grep "$sh: ...the lookup-failed note" "could not look up the merged pull requests for #353" "$(out)"

  # (#533) several merged pull requests mention the issue: every one is checked, not the first only.
  # spec-example: idd-close-merge-completeness / every candidate is checked
  # The first is another issue's pull request that only mentions #777 (its head landed); the second is #777's own.
  prs "[{\"number\":520,\"body\":\"The rest is recorded in #777.\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"},
        {\"number\":530,\"body\":\"Refs #777\",\"createdAt\":\"2026-02-02T00:00:00Z\",\"headRefOid\":\"$HEAD_ORPHAN\"}]"
  run "$sh" 777
  assert_eq   "$sh: two candidates → the helper runs once for each" 2 "$(helper_calls)"
  assert_grep "$sh: ...for the first one's head" "--branch $HEAD_OK " "$(cat "$WORK/helper.log")"
  assert_grep "$sh: ...and for the second one's head" "--branch $HEAD_ORPHAN " "$(cat "$WORK/helper.log")"
  assert_grep "$sh: ...the step says how many there are and names them" "2 merged pull requests mention #777 — each one is checked: #520 #530" "$(out)"
  assert_grep "$sh: ...the second one's commit that never landed is reported" "did NOT land in origin/main — PR #530" "$(out)"
  refute_grep "$sh: ...and the first one, whose head landed, is not" "PR #520:" "$(out)"
  # the other order: the unclean one first
  prs "[{\"number\":530,\"body\":\"Refs #777\",\"createdAt\":\"2026-02-02T00:00:00Z\",\"headRefOid\":\"$HEAD_ORPHAN\"},
        {\"number\":520,\"body\":\"The rest is recorded in #777.\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"}]"
  run "$sh" 777
  assert_eq   "$sh: the unclean one first → still both are checked" 2 "$(helper_calls)"
  assert_grep "$sh: ...and the warning names it" "did NOT land in origin/main — PR #530" "$(out)"
  # both clean
  prs "[{\"number\":520,\"body\":\"see #353\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"},
        {\"number\":400,\"body\":\"Refs #353\",\"createdAt\":\"2026-02-02T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"}]"
  run "$sh" 353
  assert_eq   "$sh: two candidates whose heads landed → both checked" 2 "$(helper_calls)"
  refute_grep "$sh: ...and nothing is reported" "Merge-completeness:" "$(out)"
  # one candidate: no count line
  prs "[{\"number\":400,\"body\":\"Refs #353\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"}]"
  run "$sh" 353
  refute_grep "$sh: one candidate → no line about several" "merged pull requests mention" "$(out)"
  # a head that is not a commit id is not handed to the helper as one
  prs "[{\"number\":400,\"body\":\"Refs #353\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"--baseline\"}]"
  run "$sh" 353
  assert_eq   "$sh: a head that is not a commit id → the helper is not called" 0 "$(helper_calls)"
  assert_grep "$sh: ...and the step says the lookup failed" "could not look up the merged pull requests for #353" "$(out)"

  # (#494) the default branch is asked of the repository that is fetched.
  # spec-example: idd-close-merge-completeness / the default branch comes from the repository that is fetched
  # Under IDD_CLOSE_STAGE_TEST=1 the local origin .../o/r.git stands for github.com/o/r (origin-repo.py).
  prs "[{\"number\":400,\"body\":\"Refs #353\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"}]"
  STAGE=1 run "$sh" 353
  assert_grep "$sh: origin is the issue's repository → gh is asked for the default branch" "repo view o/r" "$(cat "$WORK/gh.log")"
  assert_grep "$sh: ...and the helper checks against it" "--baseline $MAIN_TIP" "$(cat "$WORK/helper.log")"
  refute_grep "$sh: ...with no line about another repository" "origin of this clone is" "$(out)"
  # the issue lives in x/issues, whose default branch is trunk; origin is o/r, whose default branch is main
  STAGE=1 REPO=x/issues GH_DEFAULT=trunk run "$sh" 353
  assert_grep "$sh: origin is another repository → the baseline is origin's own default branch" "--baseline $MAIN_TIP" "$(cat "$WORK/helper.log")"
  refute_grep "$sh: ...not the default branch of the issue's repository" "origin/trunk" "$(cat "$WORK/helper.log")"
  refute_grep "$sh: ...gh is not asked for it" "repo view" "$(cat "$WORK/gh.log")"
  assert_grep "$sh: ...and one line says so" "origin of this clone is github.com/o/r, not x/issues — the default branch is read from origin" "$(out)"
  # origin is another repository and does not answer
  git -C "$C" remote set-url origin "$WORK/gone/o/r.git"
  STAGE=1 REPO=x/issues GH_DEFAULT=trunk run "$sh" 353
  assert_eq   "$sh: origin is another repository and does not answer → the helper is not called" 0 "$(helper_calls)"
  assert_grep "$sh: ...the step says it could not verify, and the close continues" "could not read the default branch — merge-completeness was not verified; close continues" "$(out)"
  git -C "$C" remote set-url origin "$O"
  # origin cannot be read as a repository (a local path, no test mode): as before, gh is asked
  REPO=x/issues run "$sh" 353
  assert_grep "$sh: origin does not read as a repository → gh is asked, as before" "repo view x/issues" "$(cat "$WORK/gh.log")"
  # the default branch cannot be read at all
  VIEW_FAIL=1 run "$sh" 353
  assert_eq   "$sh: gh repo view fails → the helper is not called" 0 "$(helper_calls)"
  assert_grep "$sh: ...and the step says it could not verify" "could not read the default branch — merge-completeness was not verified; close continues" "$(out)"

  # (review of PR #809) gh cuts the list at --limit before the caller's filter sees it.
  # spec-example: idd-close-merge-completeness / the list is read whole and the baseline is the fetched commit
  # 34 pull requests that only look like a match, then the real one: with gh's default of 30 it is never seen.
  jq -n --arg h "$HEAD_OK" '[range(0;34) | {number:(1000+.), body:"see other/repo#353", createdAt:"2026-02-01T00:00:00Z", headRefOid:$h}]
      + [{number:400, body:"Refs #353", createdAt:"2026-02-01T00:00:00Z", headRefOid:$h}]' > "$WORK/prs.json"
  run "$sh" 353
  assert_grep "$sh: the real PR is the 35th result → it is still found" "--branch $HEAD_OK --baseline $MAIN_TIP" "$(cat "$WORK/helper.log")"
  refute_grep "$sh: ...and the step does not say there is no merged PR" "$NO_PR" "$(out)"
  # the list fills the limit and nothing in it matches: not "no merged PR"
  jq -n --arg h "$HEAD_OK" '[range(0;1000) | {number:(1000+.), body:"see other/repo#353", createdAt:"2026-02-01T00:00:00Z", headRefOid:$h}]' > "$WORK/prs.json"
  run "$sh" 353
  refute_grep "$sh: the list reached its limit with only false matches → not 'no merged PR'" "$NO_PR" "$(out)"
  assert_grep "$sh: ...the step says the list was cut and nothing was verified" "the list of merged pull requests for #353 reached its limit" "$(out)"

  # (review of PR #809) the baseline is the commit a successful fetch returned.
  prs "[{\"number\":400,\"body\":\"Refs #353\",\"createdAt\":\"2026-02-01T00:00:00Z\",\"headRefOid\":\"$HEAD_OK\"}]"
  git -C "$C" remote set-url origin "$WORK/gone/o/r.git"
  run "$sh" 353
  assert_eq   "$sh: the fetch of the default branch fails → the helper is not called on the stale tracking ref" 0 "$(helper_calls)"
  assert_grep "$sh: ...and the step says so, on a line of its own" "could not fetch the default branch" "$(out)"
  assert_grep "$sh: ...and that the close continues" "merge-completeness was not verified; close continues" "$(out)"
  git -C "$C" remote set-url origin "$O"
  # a fetch refspec that does not cover main: the tracking ref stays where it was, the fetched commit is used
  git -C "$C" config remote.origin.fetch '+refs/heads/nothing:refs/remotes/origin/nothing'
  git -C "$C" update-ref refs/remotes/origin/main "$(git -C "$C" rev-parse main~1)"
  run "$sh" 353
  assert_grep "$sh: the tracking ref is stale → the baseline is the commit the fetch returned" "--baseline $MAIN_TIP" "$(cat "$WORK/helper.log")"
  git -C "$C" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'; git -C "$C" fetch -q origin

  # an issue reference that is not a number never reaches gh or git
  run "$sh" '35x'
  assert_grep "$sh: a non-numeric issue reference → skipped with a note" "is not numeric" "$(out)"
  assert_eq   "$sh: ...and gh is not asked" "" "$(cat "$WORK/gh.log")"
done

# (#813) The issue lives in x/issues and origin is o/r: the merged pull requests of o/r that cite x/issues#N are
# candidates too, and a lookup there that did not run is not "no merged PR".
# spec-example: idd-close-merge-completeness / the merged pull requests of origin's repository are candidates
origin_pr() { # number, body, head commit → one merged pull request of origin's list, as REST gives it
  printf '[{"number":%s,"created_at":"2026-02-01T00:00:00Z","merged_at":"2026-02-02T00:00:00Z","body":"%s","html_url":"https://github.com/o/r/pull/%s","merge_commit_sha":null,"head":{"ref":"idd/x","sha":"%s"}}]' "$1" "$2" "$1" "$3" > "$WORK/origin-prs.json"
}
for sh in $SHELLS; do
  prs '[]'
  origin_pr 55 'Refs x/issues#777' "$HEAD_ORPHAN"
  STAGE=1 REPO=x/issues ORIGIN_PRS="$WORK/origin-prs.json" run "$sh" 777
  assert_grep "$sh: origin's merged PR cites x/issues#777 → the helper gets its head commit" "--branch $HEAD_ORPHAN --baseline $MAIN_TIP" "$(cat "$WORK/helper.log")"
  assert_grep "$sh: ...the step says where it looked" "Step 1.55: origin of this clone is o/r, not x/issues — 1 merged pull request there cites x/issues#777: o/r#55" "$(out)"
  assert_grep "$sh: ...and the warning names the pull request with its repository" "did NOT land in origin/main — PR o/r#55:" "$(out)"
  refute_grep "$sh: ...and the step does not say there is no merged PR" "$NO_PR" "$(out)"
  # a bare #777 in origin's repository is that repository's own number
  origin_pr 56 'Refs #777' "$HEAD_ORPHAN"
  STAGE=1 REPO=x/issues ORIGIN_PRS="$WORK/origin-prs.json" run "$sh" 777
  assert_eq   "$sh: a bare #777 in origin's repository is not the issue → the helper is not called" 0 "$(helper_calls)"
  assert_grep "$sh: ...both lists were read and hold none: the direct-commit note" "$NO_PR" "$(out)"
  # origin's list cannot be read: said, and not "no merged PR"
  STAGE=1 REPO=x/issues run "$sh" 777
  assert_grep "$sh: origin's pull requests cannot be read → said" "Step 1.55: the pull requests of origin (o/r) were not looked at: " "$(out)"
  refute_grep "$sh: ...and not 'no merged PR'" "$NO_PR" "$(out)"
  # the helper itself does not run
  ( ROOT="$WORK/plugin-without-$sh"; mkdir "$ROOT" "$ROOT/scripts" || exit 1   # a new directory for each shell: ln never meets a link that is there
    for f in "$WORK"/plugin/scripts/*; do [ "${f##*/}" = issue-prs.py ] || ln -s "$f" "$ROOT/scripts/${f##*/}"; done
    STAGE=1 REPO=x/issues run "$sh" 777 )
  assert_grep "$sh: issue-prs.py does not run → said" "Step 1.55: the pull requests of origin were not looked at (the helper did not run)" "$(out)"
  refute_grep "$sh: ...and not 'no merged PR'" "$NO_PR" "$(out)"
done

# (#898) The head of a squash-merged pull request whose branch was deleted is in no other clone; GitHub keeps
# refs/pull/<N>/head, and the step fetches it when the commit is not there.
# spectra-scenario: idd-close-merge-completeness / the issue is closed in another clone / a head commit the clone does not have
git -C "$C" push -q origin "$HEAD_OK:refs/pull/400/head" "$HEAD_ORPHAN:refs/pull/410/head" "$HEAD_ORPHAN:refs/tags/on-the-orphan"
# git as the step calls it: a fetch of a pull request is on record, and reads its standard input to the end, as ssh does
REAL_GIT=$(command -v git); GITSTUB="$WORK/gitbin"; mkdir -p "$GITSTUB"
cat > "$GITSTUB/git" <<GITWRAP
#!/usr/bin/env bash
case "\$*" in *refs/pull/*) printf '%s\n' "\$*" >> "$WORK/pull.log"; cat > /dev/null ;; esac
exec "$REAL_GIT" "\$@"
GITWRAP
chmod +x "$GITSTUB/git"
F="$WORK/other-clone"
other_clone() { # a clone that never had the branches: only main
  rm -rf "$F"; : > "$WORK/pull.log"; git_fixture_init "$F" -b main; git -C "$F" remote add origin "$O"
  git -C "$F" fetch -q --no-tags origin main; git -C "$F" reset -q --hard FETCH_HEAD; REFS_BEFORE=$(git -C "$F" for-each-ref)
}
in_other() { local PATH="$GITSTUB:$PATH" C="$F"; run "$@"; }   # run(), in that clone and with that git
pr_row() { printf '{"number":%s,"body":"Refs #777","createdAt":"2026-02-01T00:00:00Z","headRefOid":"%s"}' "$1" "$2"; }
for sh in $SHELLS; do
  other_clone; prs "[$(pr_row 410 "$HEAD_ORPHAN")]"
  refute "$sh: the other clone does not have the head commit" git -C "$F" cat-file -e "$HEAD_ORPHAN^{commit}"
  in_other "$sh" 777
  assert_grep "$sh: ...it is fetched, and its commit that never landed is reported" "did NOT land in origin/main — PR #410:" "$(out)"
  refute_grep "$sh: ...and nothing says that it could not be verified" "could not verify" "$(out)"
  assert_eq   "$sh: ...no branch, tag or other ref was made" "$REFS_BEFORE" "$(git -C "$F" for-each-ref | grep -v ' refs/remotes/origin/main$')"
  # two heads that are not there: the first fetch does not eat the rest of the list
  other_clone; prs "[$(pr_row 400 "$HEAD_OK"),$(pr_row 410 "$HEAD_ORPHAN")]"
  in_other "$sh" 777
  assert_eq   "$sh: two heads that are not there → both are fetched" 2 "$(grep -c . "$WORK/pull.log")"
  assert_eq   "$sh: ...and both are checked" 2 "$(helper_calls)"
  refute_grep "$sh: ...the one that landed is clean" "PR #400" "$(out)"
  assert_grep "$sh: ...the other one is reported" "did NOT land in origin/main — PR #410:" "$(out)"
  # a second run: the commits are there now
  : > "$WORK/pull.log"; in_other "$sh" 777
  assert_eq   "$sh: a head that is there is not fetched" "" "$(cat "$WORK/pull.log")"
  # origin does not have the ref
  other_clone; prs "[$(pr_row 411 "$HEAD_ORPHAN")]"
  in_other "$sh" 777
  assert_grep "$sh: origin has no refs/pull/411/head → could not verify, and the close continues" \
    "note: Step 1.55 skipped for PR #411 '$HEAD_ORPHAN' — could not verify (cannot resolve branch" "$(out)"
  assert_grep "$sh: ...it was asked for" "refs/pull/411/head" "$(cat "$WORK/pull.log")"
  refute_grep "$sh: ...and git's own message is not shown" "fatal:" "$(cat "$WORK/out.txt" "$WORK/err.txt")"
  # the issue lives in x/issues: PR 400 there is not PR 400 of origin; o/r#410 is origin's own
  other_clone; prs "[$(pr_row 400 "$HEAD_OK")]"; origin_pr 410 'Refs x/issues#777' "$HEAD_ORPHAN"
  STAGE=1 REPO=x/issues ORIGIN_PRS="$WORK/origin-prs.json" in_other "$sh" 777
  assert_grep "$sh: origin is another repository → its own pull request's head is fetched" "did NOT land in origin/main — PR o/r#410:" "$(out)"
  refute_grep "$sh: ...not its pull request of the same number" "refs/pull/400/head" "$(cat "$WORK/pull.log")"
  assert_grep "$sh: ...and the pull request of the issue's repository is said not to be verified" "skipped for PR #400" "$(out)"
done

print_summary close-merge-lookup
