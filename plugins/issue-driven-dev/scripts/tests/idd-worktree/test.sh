#!/usr/bin/env bash
# test.sh — fixture-dir tests for idd-worktree.sh (PsychQuant/issue-driven-development#167)
#
# Each test spins up a throwaway git repo in a temp dir, runs the helper, and
# asserts behavior + exit code. Self-contained — no live GitHub / network.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../../idd-worktree.sh"

# --- assertion helpers (shared, #156) -----------------------------------------
# pass / fail / assert_eq / assert_exit / assert_true + the PASS/FAIL/FAILURES
# counters all come from the shared lib (this file was their original template).
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

# Build a throwaway git repo with one commit on branch main; echo its path.
new_repo() {
  local d
  d="$(git_fixture_mktemp)" || exit 1
  git_fixture_init "$d" -b main
  git -C "$d" config user.email t@t.t
  git -C "$d" config user.name t
  echo seed > "$d/seed.txt"
  git -C "$d" add seed.txt || exit 1
  git -C "$d" commit -qm seed || exit 1
  # Canonicalize: on macOS mktemp returns /var/... but git resolves the symlink
  # to /private/var/... — the helper returns the git-resolved path, so the test
  # must compare against the same canonical root.
  git -C "$d" rev-parse --show-toplevel
}

TMPDIRS=()
track() { TMPDIRS+=("$1"); }
cleanup_all() { for d in "${TMPDIRS[@]:-}"; do [ -n "$d" ] && rm -rf "$d"; done; }
trap 'cleanup_all; git_fixture_cleanup' EXIT

# ------------------------------------------------------------------------------
echo "== create =="

# 1. create fresh
R="$(new_repo)" || exit 1; track "$R"
OUT="$("$SCRIPT" create 167 --slug parallel-iso --repo-root "$R" 2>/dev/null)"; RC=$?
assert_exit "create fresh exits 0" 0 "$RC"
assert_true "create fresh makes worktree dir" "[ -d '$R/.claude/worktrees/idd-167' ]"
assert_eq "create fresh stdout = abs worktree path" "$R/.claude/worktrees/idd-167" "$OUT"
assert_true "create fresh makes branch idd/167-parallel-iso" \
  "git -C '$R' show-ref --verify --quiet refs/heads/idd/167-parallel-iso"
assert_true "create fresh gitignores .claude/worktrees/" \
  "git -C '$R' check-ignore -q .claude/worktrees/idd-167/"
assert_true "create does not create a host .gitignore" "[ ! -e '$R/.gitignore' ]"

# 2. create idempotent re-run
OUT2="$("$SCRIPT" create 167 --slug different-slug --repo-root "$R" 2>/dev/null)"; RC=$?
assert_exit "create idempotent exits 0" 0 "$RC"
assert_eq "create idempotent prints same path" "$R/.claude/worktrees/idd-167" "$OUT2"
WT_COUNT="$(git -C "$R" worktree list | grep -c 'idd-167')"
assert_eq "create idempotent makes no 2nd worktree" "1" "$WT_COUNT"

# 3. gitignore idempotent (no duplicate line)
GI_COUNT="$(grep -cxF '.claude/worktrees/' "$R/.git/info/exclude")"
assert_eq "gitignore line appears exactly once" "1" "$GI_COUNT"

# 4. create not-a-git-repo
PLAIN="$(git_fixture_mktemp)" || exit 1; track "$PLAIN"
"$SCRIPT" create 5 --slug x --repo-root "$PLAIN" >/dev/null 2>&1; RC=$?
assert_exit "create non-git repo exits 3" 3 "$RC"

# 5. create bad / missing N (usage)
"$SCRIPT" create abc --repo-root "$R" >/dev/null 2>&1; RC=$?
assert_exit "create non-numeric N exits 2" 2 "$RC"
"$SCRIPT" create --repo-root "$R" >/dev/null 2>&1; RC=$?
assert_exit "create missing N exits 2" 2 "$RC"

# 6. branch conflict — issue checked out at a DIFFERENT path
RC2="$(new_repo)" || exit 1; track "$RC2"
OTHER="$(git_fixture_mktemp)" || exit 1; OTHER="$OTHER/elsewhere"; track "$(dirname "$OTHER")"
git -C "$RC2" worktree add -q -b idd/167-foo "$OTHER" main
"$SCRIPT" create 167 --slug bar --repo-root "$RC2" >/dev/null 2>&1; RC=$?
assert_exit "create conflict (idd/167-* checked out elsewhere) exits 4" 4 "$RC"

# 7. bare fallback when no --slug and gh disabled
RB="$(new_repo)" || exit 1; track "$RB"
IDD_WORKTREE_NO_GH=1 "$SCRIPT" create 200 --repo-root "$RB" >/dev/null 2>&1; RC=$?
assert_exit "create bare (no slug, no gh) exits 0" 0 "$RC"
assert_true "create bare makes branch idd/200" \
  "git -C '$RB' show-ref --verify --quiet refs/heads/idd/200"

# 7b. slug from the issue title, read through lib/gh-rest.sh (REST, #416): the
# stub answers only `gh api repos/{owner}/{repo}/issues/N` and refuses porcelain
GHB="$(git_fixture_mktemp)" || exit 1; track "$GHB"
cat > "$GHB/gh" <<'STUB'
#!/usr/bin/env bash
[ "$1" = "api" ] || { echo "unexpected porcelain gh $*" >&2; exit 1; }
[ -z "${GH_ARGS_LOG:-}" ] || echo "$*" >> "$GH_ARGS_LOG"
case "$2" in
  repos/o/r/issues/203) echo '{"number":203,"title":"On Another Host"}' ;;
  'repos/{owner}/{repo}/issues/201') echo '{"number":201,"title":"Fix Login Crash!"}' ;;
  *) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
esac
STUB
chmod +x "$GHB/gh"
RT="$(new_repo)"; track "$RT"
PATH="$GHB:$PATH" "$SCRIPT" create 201 --repo-root "$RT" >/dev/null 2>&1; RC=$?
assert_exit "create with title from REST exits 0" 0 "$RC"
assert_true "title slug → branch idd/201-fix-login-crash" \
  "git -C '$RT' show-ref --verify --quiet refs/heads/idd/201-fix-login-crash"
PATH="$GHB:$PATH" "$SCRIPT" create 202 --repo-root "$RT" >/dev/null 2>&1; RC=$?
assert_exit "title lookup failing still creates (exit 0)" 0 "$RC"
assert_true "title lookup failing → bare branch idd/202" \
  "git -C '$RT' show-ref --verify --quiet refs/heads/idd/202"
# the repository asked is the one of origin, with its host — not another remote's (PR #773 review)
git -C "$RT" remote add origin git@ghe.example.com:o/r.git; git -C "$RT" remote add upstream https://github.com/x/y
GH_ARGS_LOG="$GHB/args" PATH="$GHB:$PATH" "$SCRIPT" create 203 --repo-root "$RT" >/dev/null 2>&1
assert_eq "the title is read from origin's repository, on its host" "api repos/o/r/issues/203 --hostname ghe.example.com" "$(cat "$GHB/args" 2>/dev/null)"
assert_true "… and names the branch" "git -C '$RT' show-ref --verify --quiet refs/heads/idd/203-on-another-host"
# no python of the script imports a module of the target repository
printf 'raise SystemExit("ran")\n' > "$RT/json.py"; GH_ARGS_LOG="$GHB/args2" PATH="$GHB:$PATH" "$SCRIPT" remove 203 --repo-root "$RT" >/dev/null 2>&1
git -C "$RT" worktree prune; git -C "$RT" branch -D idd/203-on-another-host >/dev/null 2>&1
printf '#!/usr/bin/env bash\necho "{\\"title\\":\\"Own Json\\"}"\n' > "$GHB/gh"; PATH="$GHB:$PATH" "$SCRIPT" create 204 --repo-root "$RT" >/dev/null 2>&1
assert_true "a json.py in the target repository is not run: the title is still read" "git -C '$RT' show-ref --verify --quiet refs/heads/idd/204-own-json"
git -C "$RT" remote remove origin; git -C "$RT" remote remove upstream

echo "== cleanup =="

# 8. cleanup clean → worktree gone, branch kept
RCl="$(new_repo)" || exit 1; track "$RCl"
"$SCRIPT" create 12 --slug a --repo-root "$RCl" >/dev/null 2>&1
"$SCRIPT" cleanup 12 --repo-root "$RCl" >/dev/null 2>&1; RC=$?
assert_exit "cleanup clean exits 0" 0 "$RC"
assert_true "cleanup clean removes worktree dir" "[ ! -d '$RCl/.claude/worktrees/idd-12' ]"
assert_true "cleanup clean keeps branch idd/12-a" \
  "git -C '$RCl' show-ref --verify --quiet refs/heads/idd/12-a"

# 9. cleanup dirty without --force → refuse exit 5, worktree intact
RD="$(new_repo)" || exit 1; track "$RD"
"$SCRIPT" create 13 --slug b --repo-root "$RD" >/dev/null 2>&1
echo dirty > "$RD/.claude/worktrees/idd-13/uncommitted.txt"
"$SCRIPT" cleanup 13 --repo-root "$RD" >/dev/null 2>&1; RC=$?
assert_exit "cleanup dirty without --force exits 5" 5 "$RC"
assert_true "cleanup dirty refuse keeps worktree" "[ -d '$RD/.claude/worktrees/idd-13' ]"

# 10. cleanup dirty WITH --force → removed
"$SCRIPT" cleanup 13 --force --repo-root "$RD" >/dev/null 2>&1; RC=$?
assert_exit "cleanup dirty --force exits 0" 0 "$RC"
assert_true "cleanup --force removes worktree" "[ ! -d '$RD/.claude/worktrees/idd-13' ]"

# 11. cleanup missing → no-op exit 0
"$SCRIPT" cleanup 999 --repo-root "$RD" >/dev/null 2>&1; RC=$?
assert_exit "cleanup missing worktree exits 0 (no-op)" 0 "$RC"

# 11b. …and the no-op SAYS it is one (#323). Exit 0 alone read the same as a
# removal, so a worktree made for the issue by something other than `create`
# was reported as cleaned up while it was still there.
NOOP_OUT="$("$SCRIPT" cleanup 999 --repo-root "$RD" 2>/dev/null)"
NOOP_ERR="$("$SCRIPT" cleanup 999 --repo-root "$RD" 2>&1 >/dev/null)"
assert_eq "cleanup no-op prints nothing on stdout" "" "$NOOP_OUT"
assert_true "cleanup no-op prints a note on stderr" \
  "printf '%s' \"\$NOOP_ERR\" | grep -q '^note: no worktree registered at .*idd-999 — nothing removed'"
assert_true "cleanup no-op with no look-alike lists none" \
  "! printf '%s' \"\$NOOP_ERR\" | grep -q 'look like issue'"

# 11c. a real removal stays silent, so silence still means "removed"
RS="$(new_repo)"; track "$RS"
"$SCRIPT" create 21 --slug s --repo-root "$RS" >/dev/null 2>&1
RM_ERR="$("$SCRIPT" cleanup 21 --repo-root "$RS" 2>&1)"; RC=$?
assert_exit "cleanup of an existing worktree exits 0" 0 "$RC"
assert_eq "cleanup of an existing worktree prints nothing" "" "$RM_ERR"

# 11d. the #323 case: the issue's worktree was made by another mechanism and is
# named idd-<N>-<slug>. cleanup <N> removes nothing, exits 0, and names it.
RH="$(new_repo)"; track "$RH"
git -C "$RH" worktree add -q -b worktree-idd-44-port-docs "$RH/.claude/worktrees/idd-44-port-docs" >/dev/null 2>&1
git -C "$RH" worktree add -q -b idd/44-other "$RH/.claude/worktrees/elsewhere" >/dev/null 2>&1
git -C "$RH" worktree add -q -b idd/440-unrelated "$RH/.claude/worktrees/idd-440-unrelated" >/dev/null 2>&1
LK_ERR="$("$SCRIPT" cleanup 44 --repo-root "$RH" 2>&1 >/dev/null)"; RC=$?
assert_exit "cleanup with only a look-alike worktree exits 0" 0 "$RC"
assert_true "…leaves the look-alike worktree in place" "[ -d '$RH/.claude/worktrees/idd-44-port-docs' ]"
assert_true "…says nothing was removed" "printf '%s' \"\$LK_ERR\" | grep -q 'nothing removed'"
assert_true "…names the idd-44-<slug> directory" \
  "printf '%s' \"\$LK_ERR\" | grep -q '/idd-44-port-docs  \\[worktree-idd-44-port-docs\\]'"
assert_true "…names a worktree whose branch is idd/44-…" \
  "printf '%s' \"\$LK_ERR\" | grep -q '/elsewhere  \\[idd/44-other\\]'"
assert_true "…does not name issue 440's worktree" "! printf '%s' \"\$LK_ERR\" | grep -q 'idd-440'"
assert_eq "…and all three worktrees are still registered" "4" "$(git -C "$RH" worktree list | wc -l | tr -d ' ')"

echo "== list =="

# 12. list shows each IDD worktree with N / branch / path
RL="$(new_repo)" || exit 1; track "$RL"
"$SCRIPT" create 12 --slug a --repo-root "$RL" >/dev/null 2>&1
"$SCRIPT" create 34 --slug b --repo-root "$RL" >/dev/null 2>&1
LIST="$("$SCRIPT" list --repo-root "$RL" 2>/dev/null)"; RC=$?
assert_exit "list exits 0" 0 "$RC"
assert_true "list mentions issue 12" "printf '%s' \"\$LIST\" | grep -q '12'"
assert_true "list mentions issue 34" "printf '%s' \"\$LIST\" | grep -q '34'"
assert_true "list mentions branch idd/12-a" "printf '%s' \"\$LIST\" | grep -q 'idd/12-a'"
assert_true "list mentions worktree path" "printf '%s' \"\$LIST\" | grep -q '.claude/worktrees/idd-34'"

# empty list → nothing + exit 0
REmpty="$(new_repo)" || exit 1; track "$REmpty"
LIST2="$("$SCRIPT" list --repo-root "$REmpty" 2>/dev/null)"; RC=$?
assert_exit "list empty exits 0" 0 "$RC"
assert_eq "list empty prints nothing" "" "$LIST2"

echo "== verify-round fixes (#167 P2) =="

# FIX-2: canonical idd-<N>/ path registered on a WRONG branch → create exits 4
# (not silent exit 0 that misleads the caller into a wrong-issue branch).
RWB="$(new_repo)" || exit 1; track "$RWB"
git -C "$RWB" worktree add -q -b idd/999-other "$RWB/.claude/worktrees/idd-50" main
"$SCRIPT" create 50 --slug x --repo-root "$RWB" >/dev/null 2>&1; RC=$?
assert_exit "create on canonical path with wrong branch exits 4 (not 0)" 4 "$RC"

# FIX-1: cleanup invoked with --repo-root pointing at a LINKED worktree still
# removes the main-tree worktree — helper anchors on the main worktree, not the
# linked one it was handed (the idd-close GC-from-worktree scenario).
RA="$(new_repo)" || exit 1; track "$RA"
WT60="$("$SCRIPT" create 60 --slug a --repo-root "$RA" 2>/dev/null)"
SIDE="$("$SCRIPT" create 61 --slug b --repo-root "$RA" 2>/dev/null)"
"$SCRIPT" cleanup 60 --repo-root "$SIDE" >/dev/null 2>&1; RC=$?
assert_exit "cleanup --repo-root <linked worktree> exits 0" 0 "$RC"
assert_true "cleanup anchored on main removes target worktree idd-60" "[ ! -d '$WT60' ]"
assert_true "cleanup did not touch unrelated worktree idd-61" "[ -d '$SIDE' ]"
# Excludes are shared with linked worktrees and must preserve host policy.
assert_true "linked worktree uses common excludes" "git -C '$SIDE' check-ignore -q .claude/worktrees/idd-99/"
printf '.claude/.idd/*\n!.claude/.idd/local.json\n' > "$RA/.gitignore"
git -C "$RA" add .gitignore && git -C "$RA" commit -qm 'host ignore policy'
"$SCRIPT" create 62 --slug c --repo-root "$SIDE" >/dev/null 2>&1
assert_true "create through linked worktree keeps tracked files clean" "git -C '$RA' diff --quiet"
assert_true "local config exception survives" "! git -C '$RA' check-ignore -q .claude/.idd/local.json"

# ------------------------------------------------------------------------------
echo "== submodules (#461) =="
# spec-example: idd-worktree-isolation / submodules at create
# The submodule remotes are local directories; git refuses file URLs for submodules unless the caller allows them,
# so the permission is in this fixture's own global config. The helper does not set it.
git config --global protocol.file.allow always
LIB="$(new_repo)" || exit 1; track "$LIB"
echo inner > "$LIB/Package.txt"; git -C "$LIB" add Package.txt && git -C "$LIB" commit -qm lib || exit 1
NEST="$(new_repo)" || exit 1; track "$NEST"
git -C "$NEST" submodule add -q "file://$LIB" "inner lib" >/dev/null 2>&1 && git -C "$NEST" commit -qm nest || exit 1
RS="$(new_repo)" || exit 1; track "$RS"
git -C "$RS" submodule add -q "file://$NEST" "deps/with space" >/dev/null 2>&1 && git -C "$RS" commit -qm sub || exit 1

OUT="$("$SCRIPT" create 70 --slug s --repo-root "$RS" 2>/dev/null)"; RC=$?
WT70="$RS/.claude/worktrees/idd-70"
assert_exit "create in a repo with a submodule exits 0" 0 "$RC"
assert_eq "stdout is still the path and nothing else" "$WT70" "$OUT"
assert_true "the submodule has its content" "[ -f '$WT70/deps/with space/seed.txt' ]"
assert_true "and so does the submodule inside it" "[ -f '$WT70/deps/with space/inner lib/Package.txt' ]"
assert_eq "the new worktree is clean" "" "$(git -C "$WT70" status --porcelain)"

# a second create does not move a submodule somebody works in
git -C "$WT70/deps/with space" -c user.email=t@t.t -c user.name=t commit -q --allow-empty -m "work in the submodule"
HEAD_SUB="$(git -C "$WT70/deps/with space" rev-parse HEAD)"
"$SCRIPT" create 70 --slug s --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "a second create exits 0" 0 "$RC"
assert_eq "and leaves an initialized submodule on the commit it is on" "$HEAD_SUB" "$(git -C "$WT70/deps/with space" rev-parse HEAD)"

# spec-example: idd-worktree-isolation / what cleanup refuses without --force
# cleanup: git itself refuses a worktree with submodules unless forced, so the helper decides what may go
"$SCRIPT" cleanup 70 --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "cleanup refuses when the submodule is on another commit (exit 5)" 5 "$RC"
git -C "$WT70" -c user.email=t@t.t -c user.name=t commit -qam "record the submodule commit"
ERR="$("$SCRIPT" cleanup 70 --repo-root "$RS" 2>&1 >/dev/null)"; RC=$?
assert_exit "cleanup refuses when a submodule commit is on no remote (exit 5)" 5 "$RC"
assert_grep "and names the submodule" "deps/with space" "$ERR"
assert_true "the worktree is still there" "[ -d '$WT70' ]"
"$SCRIPT" cleanup 70 --force --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "cleanup --force removes it" 0 "$RC"
assert_true "and it is gone" "[ ! -d '$WT70' ]"
WT71="$("$SCRIPT" create 71 --slug s --repo-root "$RS" 2>/dev/null)"
"$SCRIPT" cleanup 71 --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "a clean worktree with submodules is removed without --force" 0 "$RC"
assert_true "and it is gone" "[ -n '$WT71' ] && [ ! -d '$WT71' ]"

# a failing git command is not "nothing there": one shim per check, each failing only that command
FSHIM="$(git_fixture_mktemp)" || exit 1; track "$FSHIM"
cat > "$FSHIM/git" <<SH
#!/bin/sh
sub=""
for a in "\$@"; do case "\$a" in status|rev-list|stash) sub="\$a"; break ;; esac; done
case " \$* " in *" --git-dir="*) where=submodule ;; *) where=worktree ;; esac
[ "\$where \$sub" = "\$FAIL_AT" ] && exit 128
exec "$(command -v git)" "\$@"
SH
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$FSHIM/git"
WT78="$("$SCRIPT" create 78 --slug s --repo-root "$RS" 2>/dev/null)"
for at in "worktree status" "submodule rev-list" "submodule stash" "submodule status"; do
  FAIL_AT="$at" PATH="$FSHIM:$PATH" "$SCRIPT" cleanup 78 --repo-root "$RS" >/dev/null 2>&1; RC=$?
  assert_exit "cleanup refuses when git fails at: $at (exit 5)" 5 "$RC"
  assert_true "and the worktree is still there ($at)" "[ -n '$WT78' ] && [ -d '$WT78' ]"
done
# the submodule's repository outlives a switch to a commit without the submodule
SUBGIT="$(git -C "$WT78/deps/with space" rev-parse --absolute-git-dir)"
git -C "$WT78/deps/with space" -c user.email=t@t.t -c user.name=t commit -q --allow-empty -m "only here"
git -C "$WT78" rm -qrf --cached "deps/with space" .gitmodules >/dev/null 2>&1
rm -rf "$WT78/deps" "$WT78/.gitmodules"
git -C "$WT78" -c user.email=t@t.t -c user.name=t commit -qm "a commit without the submodule"
assert_eq "the worktree reads as clean" "" "$(git -C "$WT78" status --porcelain)"
assert_true "and the submodule's repository is still there" "[ -d '$SUBGIT/objects' ]"
ERR="$("$SCRIPT" cleanup 78 --repo-root "$RS" 2>&1 >/dev/null)"; RC=$?
assert_exit "cleanup refuses for the commit in it (exit 5)" 5 "$RC"
assert_grep "and names the submodule" "deps/with space" "$ERR"
assert_true "the commit is still there" "[ -d '$SUBGIT/objects' ]"
"$SCRIPT" cleanup 78 --force --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "--force still removes it" 0 "$RC"
# a commit made on a detached HEAD (how git checks a submodule out) and left behind by the next update
WT79="$("$SCRIPT" create 79 --slug s --repo-root "$RS" 2>/dev/null)"
git -C "$WT79/deps/with space/inner lib" -c user.email=t@t.t -c user.name=t commit -q --allow-empty -m "left behind"
git -C "$WT79" submodule --quiet update --recursive >/dev/null 2>&1
assert_eq "the worktree reads as clean (nested)" "" "$(git -C "$WT79" status --porcelain)"
ERR="$("$SCRIPT" cleanup 79 --repo-root "$RS" 2>&1 >/dev/null)"; RC=$?
assert_exit "cleanup refuses for a commit only the reflog of a nested submodule has" 5 "$RC"
assert_grep "and names it" "inner lib" "$ERR"
"$SCRIPT" cleanup 79 --force --repo-root "$RS" >/dev/null 2>&1

# a worktree made without its submodules (by an earlier version) gets them on the next create
git -C "$RS" worktree add -q -b idd/72-old "$RS/.claude/worktrees/idd-72" main
"$SCRIPT" create 72 --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "create on an existing worktree without submodule content exits 0" 0 "$RC"
assert_true "and fills it in" "[ -f '$RS/.claude/worktrees/idd-72/deps/with space/seed.txt' ]"

git -C "$RS/.claude/worktrees/idd-72/deps/with space" submodule deinit -q -f "inner lib" || exit 1
"$SCRIPT" create 72 --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "only the submodule inside the submodule has no content: exit 0" 0 "$RC"
assert_true "and that one is filled in" "[ -f '$RS/.claude/worktrees/idd-72/deps/with space/inner lib/Package.txt' ]"

# a submodule the configuration turns off is reported, not a failure
git -C "$RS" config "submodule.deps/with space.update" none
ERR="$("$SCRIPT" create 73 --slug s --repo-root "$RS" 2>&1 >/dev/null)"; RC=$?
assert_exit "a submodule set to update=none does not fail create" 0 "$RC"
assert_grep "and stderr says which one has no content" "deps/with space" "$ERR"
git -C "$RS" config --unset "submodule.deps/with space.update"

# a submodule that cannot be fetched
RF="$(new_repo)" || exit 1; track "$RF"
GONE="$(new_repo)" || exit 1; track "$GONE"
git -C "$RF" submodule add -q "file://$GONE" deps/gone >/dev/null 2>&1 && git -C "$RF" commit -qm sub || exit 1
rm -rf "$RF/.git/modules" "$GONE"
OUT="$("$SCRIPT" create 74 --slug s --repo-root "$RF" 2>"$RF.err")"; RC=$?
ERR="$(cat "$RF.err")"; rm -f "$RF.err"
assert_exit "a submodule that cannot be fetched: exit 6" 6 "$RC"
assert_eq "no path on stdout, so no caller takes it as a worktree" "" "$OUT"
assert_grep "the message says what failed" "submodules could not be initialized" "$ERR"
assert_true "the worktree made by this call is gone" "[ ! -e '$RF/.claude/worktrees/idd-74' ]"
assert_eq "and git has no record of it" "0" "$(git -C "$RF" worktree list | grep -c idd-74)"
assert_true "the branch made by this call is gone too" "! git -C '$RF' show-ref --verify --quiet refs/heads/idd/74-s"
git -C "$RF" branch idd/75-s main
"$SCRIPT" create 75 --slug s --repo-root "$RF" >/dev/null 2>&1; RC=$?
assert_exit "the same failure on a branch that was already there: exit 6" 6 "$RC"
assert_true "that branch is kept" "git -C '$RF' show-ref --verify --quiet refs/heads/idd/75-s"
git -C "$RF" worktree add -q -b idd/76-s "$RF/.claude/worktrees/idd-76" main
OUT="$("$SCRIPT" create 76 --repo-root "$RF" 2>/dev/null)"; RC=$?
assert_exit "the same failure in a worktree that was already there: exit 6" 6 "$RC"
assert_eq "no path on stdout" "" "$OUT"
assert_true "that worktree is kept" "[ -f '$RF/.claude/worktrees/idd-76/seed.txt' ]"

# no .gitmodules: git submodule is not called
R0="$(new_repo)" || exit 1; track "$R0"
SHIM="$(git_fixture_mktemp)" || exit 1; track "$SHIM"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = submodule ] && echo called >> "%s/log"; done\nexec "%s" "$@"\n' "$SHIM" "$(command -v git)" > "$SHIM/git"
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$SHIM/git"
PATH="$SHIM:$PATH" "$SCRIPT" create 77 --slug s --repo-root "$R0" >/dev/null 2>&1; RC=$?
assert_exit "a repo without .gitmodules: exit 0" 0 "$RC"
assert_true "and git submodule was not called" "[ ! -e '$SHIM/log' ]"

# ------------------------------------------------------------------------------
echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf 'FAILED:\n'; printf '  - %s\n' "${FAILURES[@]}"
  exit 1
fi
echo "ALL GREEN"
exit 0
