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
  'repos/{owner}/{repo}/issues/205') echo '{"number":205,"title":"修正匯出時的錯誤"}' ;;
  'repos/{owner}/{repo}/issues/207') echo '{"number":207,"title":" "}' ;;
  *) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
esac
STUB
chmod +x "$GHB/gh"
RT="$(new_repo)"; track "$RT"
PATH="$GHB:$PATH" "$SCRIPT" create 201 --repo-root "$RT" >/dev/null 2>&1; RC=$?
assert_exit "create with title from REST exits 0" 0 "$RC"
assert_true "title slug → branch idd/201-fix-login-crash" \
  "git -C '$RT' show-ref --verify --quiet refs/heads/idd/201-fix-login-crash"
# spectra-scenario: idd-worktree-isolation / The title has no slug
PATH="$GHB:$PATH" "$SCRIPT" create 205 --repo-root "$RT" >/dev/null 2>&1
assert_eq "a title in Chinese has no slug → bare branch idd/205 (#935)" "idd/205" "$(git -C "$RT" branch --list 'idd/205*' --format='%(refname:short)')"
# spectra-scenario: idd-worktree-isolation / A slug that is given and blank / what the slug is made from
for s in "" " " "　"; do
  OUT=$(PATH="$GHB:$PATH" "$SCRIPT" create 206 --slug "$s" --repo-root "$RT" 2> "$GHB/err"); RC=$?
  assert_eq "--slug [$s] is given and blank → exit 2, no path, no branch, no worktree (#935)" "2|||none" "$RC|$OUT|$(git -C "$RT" branch --list 'idd/206*')|$([ -e "$RT/.claude/worktrees/idd-206" ] && echo there || echo none)"
  assert_output_grep "… and it says why" "--slug was given without a value" "$GHB/err"
done
"$SCRIPT" create 206 --repo-root "$RT" --slug > /dev/null 2>&1; assert_exit "--slug as the last word → exit 2" 2 "$?"
"$SCRIPT" create 206 --slug= --repo-root "$RT" > /dev/null 2>&1; assert_exit "--slug= → exit 2" 2 "$?"
"$SCRIPT" create 206 --slug 中文 --repo-root "$RT" > /dev/null 2>&1
assert_eq "--slug 中文 is not blank and has no slug → idd/206" "idd/206" "$(git -C "$RT" branch --list 'idd/206*' --format='%(refname:short)')"
ERR=$(PATH="$GHB:$PATH" "$SCRIPT" create 207 --repo-root "$RT" 2>&1 > /dev/null); RC=$?
assert_eq "a blank title is no title source → idd/207, without an error" "0|idd/207|" "$RC|$(git -C "$RT" branch --list 'idd/207*' --format='%(refname:short)')|$ERR"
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
git -C "$RH" worktree add -q -b idd/45 "$RH/.claude/worktrees/bare" >/dev/null 2>&1
assert_grep "a worktree on the bare branch idd/45 is named for 45 (#935)" '/bare  [idd/45]' "$("$SCRIPT" cleanup 45 --repo-root "$RH" 2>&1 >/dev/null)"
git -C "$RH" worktree remove "$RH/.claude/worktrees/bare"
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

# spec-example: idd-worktree-isolation / what cleanup does with submodules
# left_in_place <what> <N>: cleanup without --force leaves the worktree, says so in one line, and exits 7
left_in_place() {
  local err rc
  err="$("$SCRIPT" cleanup "$2" --repo-root "$RS" 2>&1)"; rc=$?
  assert_exit "cleanup, $1: exit 7" 7 "$rc"
  assert_true "cleanup, $1: the worktree is still there" "[ -f '$RS/.claude/worktrees/idd-$2/seed.txt' ]"
  assert_eq "cleanup, $1: one line" 1 "$(printf '%s\n' "$err" | wc -l | tr -d ' ')"
  assert_grep "cleanup, $1: it names the worktree" "$RS/.claude/worktrees/idd-$2 is left in place: it holds submodules" "$err"
  assert_grep "cleanup, $1: and the command that removes it" "cleanup $2 --force" "$err"
}
left_in_place "a commit made in a submodule" 70
WT71="$("$SCRIPT" create 71 --slug s --repo-root "$RS" 2>/dev/null)"
left_in_place "submodules with nothing changed" 71
git -C "$WT71" submodule --quiet deinit -f --all >/dev/null 2>&1
left_in_place "submodules after deinit" 71
WT78="$("$SCRIPT" create 78 --slug s --repo-root "$RS" 2>/dev/null)"
git -C "$WT78" rm -qrf --cached "deps/with space" .gitmodules >/dev/null 2>&1
rm -rf "$WT78/deps" "$WT78/.gitmodules"
git -C "$WT78" -c user.email=t@t.t -c user.name=t commit -qm "a commit without the submodule"
left_in_place "a commit that no longer has the submodule" 78
git -C "$RS" worktree add -q -b idd/79-old "$RS/.claude/worktrees/idd-79" main
rmdir "$RS/.claude/worktrees/idd-79/deps/with space"; git clone -q "file://$NEST" "$RS/.claude/worktrees/idd-79/deps/with space" 2>/dev/null
left_in_place "a submodule with its repository in its own folder" 79
for n in 70 71 78 79; do
  "$SCRIPT" cleanup "$n" --force --repo-root "$RS" >/dev/null 2>&1; RC=$?
  assert_exit "cleanup --force removes idd-$n" 0 "$RC"
  assert_true "and it is gone (idd-$n)" "[ ! -d '$RS/.claude/worktrees/idd-$n' ]"
done
git -C "$RS" worktree add -q -b idd/80-none "$RS/.claude/worktrees/idd-80" main
"$SCRIPT" cleanup 80 --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "a worktree whose submodules were never initialized is removed as before" 0 "$RC"

# spectra-scenario: concurrent-session-tree-lock / A session that may write only in its worktree / what finds a clone at a given place
# #880: the clone of an issue that `idd-clone.py create --dir` put into the worktree is not deleted with it
RC8="$(new_repo)" || exit 1; track "$RC8"; ORIGIN8="$(new_repo)" || exit 1; track "$ORIGIN8"; git -C "$RC8" remote add origin "$ORIGIN8"
WT82="$("$SCRIPT" create 82 --slug s --repo-root "$RC8" 2>/dev/null)"
IN82="$(python3 "$HERE/../../idd-clone.py" create 82 --repo-root "$WT82" --dir "$WT82/.claude/worktrees/clone-82" 2>/dev/null | tail -1)"
assert_eq "fixture: git shows no clone in the worktree" "" "$(git -C "$WT82" status --porcelain)"
ERR82="$("$SCRIPT" cleanup 82 --repo-root "$RC8" 2>&1)"; RC=$?
assert_exit "cleanup, a clone in the worktree: exit 7" 7 "$RC"
assert_true "…both are still there" "[ -d '$IN82/.git' ]"
assert_grep "…it names the clone" ".claude/worktrees/clone-82: a clone made with idd-clone.py" "$ERR82"
PL82="$RC8/.git/idd-clone-places"; cp "$PL82" "$RC8/.git/places-kept"; printf '[broken' > "$PL82"
"$SCRIPT" cleanup 82 --repo-root "$RC8" >/dev/null 2>&1; RC=$?
assert_exit "…and when the record cannot be read: the same, it reads the disk" 7 "$RC"; assert_true "…both are still there" "[ -d '$IN82/.git' ]"
mv "$RC8/.git/places-kept" "$PL82"
# the record names nothing any more once the worktree was moved (review of #880)
git -C "$RC8" worktree move "$WT82" "$RC8/.claude/worktrees/idd-85" || exit 1
"$SCRIPT" cleanup 85 --repo-root "$RC8" >/dev/null 2>&1; RC=$?
assert_exit "cleanup, the worktree with the clone was moved: exit 7" 7 "$RC"
assert_true "…both are still there" "[ -d '$RC8/.claude/worktrees/idd-85/.claude/worktrees/clone-82/.git' ]"
git -C "$RC8" worktree move "$RC8/.claude/worktrees/idd-85" "$WT82" || exit 1
# spectra-scenario: concurrent-session-tree-lock / A clone with another repository in it / which repositories keep the folder around them
WT86="$("$SCRIPT" create 86 --slug s --repo-root "$RC8" 2>/dev/null)"; echo 'build/' >> "$RC8/.git/info/exclude"; mkdir -p "$WT86/build"
git clone -q "$RC8" "$WT86/build/x" 2>/dev/null; git -C "$WT86/build/x" -c user.email=t@t.t -c user.name=t commit -q --allow-empty -m own
ERR86="$("$SCRIPT" cleanup 86 --repo-root "$RC8" 2>&1)"; RC=$?
assert_exit "cleanup, a repository in an ignored folder with a commit of its own: exit 7" 7 "$RC"; assert_true "…it is still there" "[ -d '$WT86/build/x/.git' ]"
assert_grep "…it names it" "build/x: a repository with 1 commit(s)" "$ERR86"
git -C "$WT86/build/x" reset -q --hard HEAD~1; "$SCRIPT" cleanup 86 --repo-root "$RC8" >/dev/null 2>&1; RC=$?
assert_exit "…with nothing of its own the worktree goes" 0 "$RC"; assert_true "…it is gone" "[ -n '$WT86' ] && [ ! -e '$WT86' ]"
python3 "$HERE/../../idd-clone.py" cleanup 82 --repo-root "$RC8" >/dev/null 2>&1
"$SCRIPT" cleanup 82 --repo-root "$RC8" >/dev/null 2>&1; RC=$?
assert_exit "…and once the clone is removed the worktree goes" 0 "$RC"

# spec-example: idd-worktree-isolation / the cleanup step of idd-close
# idd-close Step 6.7, as written: a worktree left in place is neither a failure nor the end of the close
WT81="$("$SCRIPT" create 81 --slug s --repo-root "$RS" 2>/dev/null)"
awk '/^WT_HELPER=/{f=1} f&&/^```/{exit} f' "$HERE/../../../skills/idd-close/SKILL.md" > "$RS.gc.sh"
OUT="$(CLAUDE_PLUGIN_ROOT="$HERE/../../.." NUMBER=81 CWD="$RS" bash "$RS.gc.sh" 2>&1)"; RC=$?; rm -f "$RS.gc.sh"
assert_exit "the cleanup step of idd-close ends with 0" 0 "$RC"
assert_grep "and shows the helper's line" "is left in place: it holds submodules" "$OUT"
refute_grep "and does not call it a failure" "GC failed" "$OUT"
assert_true "the worktree is there" "[ -n '$WT81' ] && [ -d '$WT81' ]"
"$SCRIPT" cleanup 81 --force --repo-root "$RS" >/dev/null 2>&1

# a worktree made without its submodules (by an earlier version) gets them on the next create
git -C "$RS" worktree add -q -b idd/72-old "$RS/.claude/worktrees/idd-72" main
"$SCRIPT" create 72 --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "create on an existing worktree without submodule content exits 0" 0 "$RC"
assert_true "and fills it in" "[ -f '$RS/.claude/worktrees/idd-72/deps/with space/seed.txt' ]"

git -C "$RS/.claude/worktrees/idd-72/deps/with space" submodule deinit -q -f "inner lib" || exit 1
"$SCRIPT" create 72 --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "only the submodule inside the submodule has no content: exit 0" 0 "$RC"
assert_true "and that one is filled in" "[ -f '$RS/.claude/worktrees/idd-72/deps/with space/inner lib/Package.txt' ]"

# the submodule's folder, or the folder above it, is not there at all
rm -rf "$RS/.claude/worktrees/idd-72/deps"
"$SCRIPT" create 72 --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "the folders of an initialized submodule are gone: exit 0" 0 "$RC"
assert_true "and they are back, the nested one too" "[ -f '$RS/.claude/worktrees/idd-72/deps/with space/inner lib/Package.txt' ]"
git -C "$RS" worktree add -q -b idd/82-old "$RS/.claude/worktrees/idd-82" main
rm -rf "$RS/.claude/worktrees/idd-82/deps"
"$SCRIPT" create 82 --repo-root "$RS" >/dev/null 2>&1; RC=$?
assert_exit "the folders of a submodule that was never initialized are gone: exit 0" 0 "$RC"
assert_true "and they are there with the content" "[ -f '$RS/.claude/worktrees/idd-82/deps/with space/seed.txt' ]"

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

echo "== files that are kept in the worktree only (#420) =="
# spec-example: idd-worktree-isolation / what cleanup does with kept attachments
RL="$(new_repo)" || exit 1; track "$RL"
ATT=.claude/.idd/attachments/issue-7
keep() { # N where: a worktree with a photo that git ignores in <where>, and everything else committed
  WL="$("$SCRIPT" create "$1" --slug s --repo-root "$RL" 2>/dev/null)" && mkdir -p "$WL/$2" && printf 'photo bytes' > "$WL/$2/photo.jpg" || exit 1
  printf '{"files": []}\n' > "$WL/$2/_manifest.json"
  printf '.claude/.idd/attachments/*/*\n!.claude/.idd/attachments/*/_manifest.json\n' > "$WL/${2%%.claude/*}.gitignore"
  git -C "$WL" add -A && git -C "$WL" commit -qm "keep $1" || exit 1
}
for where in "$ATT" "pkg/$ATT"; do
  case "$where" in pkg/*) n=92 ;; *) n=91 ;; esac
  keep "$n" "$where"
  assert_eq "kept file, idd-$n: git status shows nothing" "" "$(git -C "$WL" status --porcelain)"
  ERR="$("$SCRIPT" cleanup "$n" --repo-root "$RL" 2>&1)"; RC=$?
  assert_exit "kept file, idd-$n: cleanup exits 8" 8 "$RC"
  assert_eq "kept file, idd-$n: the file is as it was" "photo bytes" "$(cat "$WL/$where/photo.jpg" 2>/dev/null)"
  assert_grep "kept file, idd-$n: it names the file" "$where/photo.jpg" "$ERR"
  assert_grep "kept file, idd-$n: and the command that removes it" "cleanup $n --force" "$ERR"
done
printf 'edit' >> "$RL/.claude/worktrees/idd-91/seed.txt"
ERR="$("$SCRIPT" cleanup 91 --repo-root "$RL" 2>&1)"; RC=$?
assert_exit "kept file in a dirty worktree: exit 5 as before" 5 "$RC"
assert_grep "...which speaks of --force, so it names the file as well" "$ATT/photo.jpg" "$ERR"
mkdir -p "$RL/.claude/worktrees/idd-91/build"; git clone -q "$RL" "$RL/.claude/worktrees/idd-91/build/x"; printf x > "$RL/.claude/worktrees/idd-91/build/x/new.txt"
ERR="$("$SCRIPT" cleanup 91 --repo-root "$RL" 2>&1)"; RC=$?
assert_exit "kept file beside another repository (#880): exit 7" 7 "$RC"
assert_grep "...which speaks of --force, so it names the file as well" "$ATT/photo.jpg" "$ERR"
"$SCRIPT" cleanup 91 --force --repo-root "$RL" >/dev/null 2>&1; RC=$?
assert_eq "kept file, --force: removed" "0|gone" "$RC|$([ -e "$RL/.claude/worktrees/idd-91" ] && echo there || echo gone)"
rm "$RL/.claude/worktrees/idd-92/pkg/$ATT/photo.jpg"; "$SCRIPT" cleanup 92 --repo-root "$RL" >/dev/null 2>&1; RC=$?
assert_eq "only the committed manifest is there: removed" "0|gone" "$RC|$([ -e "$RL/.claude/worktrees/idd-92" ] && echo there || echo gone)"
# untracked, not ignored, in a repository that tells git not to show untracked files: git status calls it clean
WL="$("$SCRIPT" create 93 --slug s --repo-root "$RL" 2>/dev/null)" || exit 1; mkdir -p "$WL/$ATT"; printf x > "$WL/$ATT/photo.jpg"
git -C "$RL" config status.showUntrackedFiles no; ERR="$("$SCRIPT" cleanup 93 --repo-root "$RL" 2>&1)"; RC=$?
assert_eq "kept file git status is told not to show: exit 8, still there" "8|x" "$RC|$(cat "$WL/$ATT/photo.jpg" 2>/dev/null)"
awk '/^WT_HELPER=/{f=1} f&&/^```/{exit} f' "$HERE/../../../skills/idd-close/SKILL.md" > "$RL/gc.sh"
CLAUDE_PLUGIN_ROOT="$HERE/../../.." NUMBER=93 CWD="$RL" bash "$RL/gc.sh" >"$RL/gc.out" 2>&1; RC=$?
assert_eq "the cleanup step of idd-close: exit 0, the worktree stays" "0|there" "$RC|$([ -e "$WL" ] && echo there || echo gone)"
assert_grep "...it shows the helper's line" "$ATT/photo.jpg" "$(cat "$RL/gc.out")"
refute_grep "...and does not call it a failure" "GC failed" "$(cat "$RL/gc.out")"

echo "== a submodule checkout (#865) =="
# spec-example: idd-worktree-isolation / the main working tree of each kind of repository
R9="$(new_repo)" || exit 1; track "$R9"; TOP="$(new_repo)" || exit 1; track "$TOP"
git -C "$TOP" submodule add -q "file://$R9" sub >/dev/null 2>&1 && git -C "$TOP" commit -qm sub || exit 1
SUB="$TOP/sub"
OUT="$("$SCRIPT" create 7 --slug s --repo-root "$SUB" 2>/dev/null)"; RC=$?
assert_exit "submodule: create exits 0" 0 "$RC"
assert_eq "submodule: create makes the worktree below the submodule's working tree" "$SUB/.claude/worktrees/idd-7" "$OUT"
assert_true "submodule: and nothing inside the git directory" "[ ! -e '$TOP/.git/modules/sub/.claude' ]"
assert_eq "submodule: its status shows nothing new" "" "$(git -C "$SUB" status --porcelain)"
assert_eq "submodule: create from inside that worktree finds the same place" "$SUB/.claude/worktrees/idd-8" "$("$SCRIPT" create 8 --slug s --repo-root "$OUT" 2>/dev/null)"
assert_eq "submodule: list names both" "7 8" "$("$SCRIPT" list --repo-root "$SUB" | cut -f1 | tr '\n' ' ' | sed 's/ $//')"
"$SCRIPT" cleanup 7 --repo-root "$SUB" 2>"$TOP/err"; RC=$?
assert_exit "submodule: cleanup exits 0" 0 "$RC"
assert_true "submodule: and the worktree is gone" "[ ! -e '$SUB/.claude/worktrees/idd-7' ]"
"$SCRIPT" cleanup 8 --repo-root "$SUB/.claude/worktrees/idd-8" 2>/dev/null
assert_true "submodule: cleanup from inside a worktree finds it too" "[ ! -e '$SUB/.claude/worktrees/idd-8' ]"
BARE="$(git_fixture_mktemp)" || exit 1; track "$BARE"
git clone -q --bare "$R9" "$BARE/b.git"; git -C "$BARE/b.git" worktree add -q -b lane "$BARE/lane" main
for sub in "create 9 --slug s" "cleanup 9" list; do
  "$SCRIPT" $sub --repo-root "$BARE/lane" >"$BARE/out" 2>"$BARE/err"; RC=$?
  assert_exit "no main working tree (a bare repository): $sub exits 3" 3 "$RC"
  assert_grep "no main working tree: $sub says so" "could not resolve the main working tree" "$(cat "$BARE/err")"
done
assert_true "no main working tree: nothing was made in the git directory" "[ ! -e '$BARE/b.git/.claude' ]"

# ------------------------------------------------------------------------------
echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf 'FAILED:\n'; printf '  - %s\n' "${FAILURES[@]}"
  exit 1
fi
echo "ALL GREEN"
exit 0
