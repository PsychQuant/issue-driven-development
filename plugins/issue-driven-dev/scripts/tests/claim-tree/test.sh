#!/usr/bin/env bash
# claim-tree — the folder a PR-mode /idd-all run works in is settled before its branch is made (#842).
# Self-contained: throwaway repositories, a bare repository as origin, no network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
OTHER=""; trap '[ -z "$OTHER" ] || kill "$OTHER" 2>/dev/null; git_fixture_cleanup' EXIT
WORK=$(git_fixture_mktemp) || exit 1
git config --global protocol.file.allow always
unset CLAUDE_PID CLAUDE_CODE_SESSION_ID IDD_SESSION_ID
sleep 600 & OTHER=$!

SEQ=0
new_main() {   # sets M (the main folder) and O (its origin)
  SEQ=$((SEQ + 1)); O="$WORK/origin$SEQ.git"; M="$WORK/main$SEQ"
  git_fixture_init "$O" --bare -b main; git_fixture_init "$M" -b main
  git -C "$M" config user.email dev@example.test; git -C "$M" config user.name "Dev Example"
  git -C "$M" remote add origin "$O"
  echo seed > "$M/seed.txt"; git -C "$M" add seed.txt; git -C "$M" commit -qm seed
  git -C "$M" push -q origin main
  M="$(git -C "$M" rev-parse --show-toplevel)"
}
hold() { bash "$PLUGIN/scripts/idd-tree-lock.sh" acquire --repo "$1" --id other --pid "$OTHER"; }
claim() { OUT="$(bash "$PLUGIN/scripts/claim-tree.sh" --cwd "$1" --issue "$2" --session-of "$$" 2>"$WORK/err")"; RC=$?; ERR="$(cat "$WORK/err")"; }
row() { assert_eq "$1" "$2|$3" "$RC|$OUT"; }

# spec-example: concurrent-session-tree-lock / the folder of a pull-request run
new_main; claim "$M" 31;           row "free lock → the folder itself" 0 "$M"
claim "$M" 31;                     row "this session's own lock → the folder itself" 0 "$M"
assert_true "… and no clone is made" "[ ! -e '$M/.claude/worktrees' ]"
new_main; hold "$M"; claim "$M" 31; C="$M/.claude/worktrees/clone-31"
row "held → the clone of the issue" 0 "$C"
assert_eq "… the main folder stays on its branch" main "$(git -C "$M" branch --show-current)"
assert_eq "… the clone is locked by this session" "tree-$$" "$(sed -n 's/^holder=//p' "$C/.claude/.idd/tree-lock")"
claim "$M" 31;                     row "held, asked again → the same clone" 0 "$C"
rm -f "$C/.claude/.idd/tree-lock"; hold "$C"
claim "$M" 31;                     row "held, and another session works in the clone of the issue" 3 ""
claim "$C" 31;                     row "the given folder is such a clone, and it is held" 3 ""
claim "$M" "";                     row "held, no issue number yet → the folder itself" 0 "$M"
assert_grep "… with a note" "settled when the branch is made" "$ERR"
new_main; git -C "$M" remote remove origin; hold "$M"; claim "$M" 31
row "held, and no clone can be made" 4 ""
assert_grep "… with the reason" "has no origin" "$ERR"
new_main; touch "$M/.claude"; claim "$M" 31; row "the lock cannot be written → the folder itself" 0 "$M"
assert_grep "… with a warning" "without it" "$ERR"
claim "$M" abc; assert_exit "an issue that is no number is usage" 2 "$RC"

echo "claim-tree: the clone holds its submodules"
# spec-example: concurrent-session-tree-lock / the submodules of the clone
new_main; LIB="$O" INNER=""; new_main; INNER="$O"
git_fixture_init "$WORK/libsrc" -b main; git -C "$WORK/libsrc" config user.email d@example.test; git -C "$WORK/libsrc" config user.name D
git -C "$WORK/libsrc" submodule add -q "$INNER" deep/inner; git -C "$WORK/libsrc" commit -qm nested
git -C "$WORK/libsrc" push -q --force "$LIB" main
new_main; git -C "$M" submodule add -q "$LIB" "mods/lib a"; git -C "$M" commit -qm sub; git -C "$M" push -q origin main
hold "$M"; claim "$M" 31; C="$M/.claude/worktrees/clone-31"
row "a repository with a submodule → its clone" 0 "$C"
assert_true "… the submodule has its content, the nested one too" "[ -e '$C/mods/lib a/deep/inner/seed.txt' ]"
assert_eq "… and the clone is clean" "" "$(git -C "$C" status --porcelain)"
echo mine > "$C/mods/lib a/deep/inner/seed.txt"; claim "$M" 31
assert_eq "a clone that is used again keeps the work in its submodules" mine "$(cat "$C/mods/lib a/deep/inner/seed.txt")"
git -C "$C" submodule deinit -q -f "mods/lib a"; claim "$M" 31
assert_true "… and gets a submodule that has no content" "[ -e '$C/mods/lib a/deep/inner/seed.txt' ]"
mv "$LIB" "$LIB.gone"; new_main
git -C "$M" submodule add -q "$LIB.gone" mods/lib >/dev/null 2>&1; git -C "$M" commit -qm sub; git -C "$M" push -q origin main
mv "$LIB.gone" "$LIB"; hold "$M"; claim "$M" 31
row "a submodule that cannot be fetched → no folder" 4 ""
assert_grep "… with the reason" "submodules of the clone for #31 could not be checked out" "$ERR"
assert_eq "… and nothing is left" "" "$(ls -A "$M/.claude/worktrees")"

echo "claim-tree: idd-all asks before it writes or checks out"
SK="$PLUGIN/skills/idd-all/SKILL.md"
python3 - "$SK" "$WORK" <<'PY'
import re, sys
text = open(sys.argv[1], encoding='utf-8').read()
blocks = re.findall(r'```bash\n(.*?)\n```', text, re.S)
open(sys.argv[2] + '/notice.sh', 'w').write(next(b for b in blocks if b.startswith('# #842: the folder is settled')) + '\n')
PY
mkdir "$WORK/bin"; ln -s "$(type -P false)" "$WORK/bin/gh"   # GitHub answers nothing: the spec preflight of the block goes on
notice() { # shell, path, interaction — the block as written; prints its output
  local nf=(); [ "$1" = bash ] || nf=(-f)   # no startup file of the machine
  ( cd "$M" && env PATH="$WORK/bin:$PATH" GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$PLUGIN" CWD="$M" N=31 PATH_AXIS="$2" INTERACTION="$3" REASON=r "$1" ${nf[@]+"${nf[@]}"} "$WORK/notice.sh" 2>&1 )
}
for sh in bash zsh; do
  new_main; hold "$M"; OUT="$(notice "$sh" PR unattended)"
  assert_grep "$sh: the run says where it works" "→ Working in: $M/.claude/worktrees/clone-31" "$OUT"
  assert_true "$sh: the marker is in the clone and not in the folder of the other session" \
    "[ -f '$M/.claude/worktrees/clone-31/.claude/.idd/state/unattended.json' ] && [ ! -e '$M/.claude/.idd/state/unattended.json' ]"
  new_main; hold "$M"; OUT="$(notice "$sh" direct-commit attended)"
  assert_grep "$sh: a direct commit stays in the folder of the user" "→ Working in: $M" "$OUT"
  assert_true "$sh: … and no clone is made" "[ ! -e '$M/.claude/worktrees' ]"
  new_main; git -C "$M" remote remove origin; hold "$M"; OUT="$(notice "$sh" PR unattended)"; rc=$?
  assert_exit "$sh: without a folder the run stops" 3 "$rc"
  assert_true "$sh: … and wrote no marker" "[ ! -e '$M/.claude/.idd/state/unattended.json' ]"
done
print_summary "claim-tree"
