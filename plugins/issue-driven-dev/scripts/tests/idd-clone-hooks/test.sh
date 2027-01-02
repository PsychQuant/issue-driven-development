#!/usr/bin/env bash
# idd-clone-hooks — the git hooks of the main folder and the clone `idd-clone.py create` makes (#997). `git clone`
# copies neither core.hooksPath nor the files in .git/hooks, and git says nothing when there is no hook: a push from the
# clone looked the same as one whose pre-push had passed.
#
# Self-contained: throwaway repositories, a bare repository as origin, no network. Every hook of a fixture writes its
# name to a file outside the repositories, so that the test sees which one ran.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SCRIPT="$PLUGIN/scripts/idd-clone.py"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
trap 'git_fixture_cleanup' EXIT
WORK=$(git_fixture_mktemp) || exit 1

echo "idd-clone-hooks: the git hooks of the main folder in the clone of an issue"

SEQ=0
new_main() {   # sets M (the main folder), O (its origin), D (where the clone of #7 goes) and RAN (what the hooks wrote)
  SEQ=$((SEQ + 1))
  O="$WORK/origin$SEQ.git"; M="$WORK/main$SEQ"; RAN="$WORK/ran$SEQ"; : > "$RAN"
  git_fixture_init "$O" --bare -b main
  git_fixture_init "$M" -b main
  git -C "$M" remote add origin "$O"
  echo seed > "$M/seed.txt"; git -C "$M" add seed.txt; git -C "$M" commit -qm seed
  git -C "$M" push -q origin main
  M="$(git -C "$M" rev-parse --show-toplevel)"; D="$M/.claude/worktrees/clone-7"
}
run() { OUT="$(python3 "$SCRIPT" "$@" 2>"$WORK/err")"; RC=$?; ERR="$(cat "$WORK/err")"; LINE="$(printf '%s\n' "$ERR" | grep '^hooks: ')"; }
mode() { python3 -c 'import os,sys; os.chmod(sys.argv[2], int(sys.argv[1], 8))' "$1" "$2"; }
hook() {   # file [exit code] — an executable hook that writes its name to $RAN
  mkdir -p "$(dirname "$1")"; printf '#!/bin/sh\necho %s >> "%s"\nexit %s\n' "$(basename "$1")" "$RAN" "${2:-0}" > "$1"; mode 755 "$1"; }
publish() { git -C "$M" add -A; git -C "$M" -c core.hooksPath=/dev/null commit -qm hooks; git -C "$M" -c core.hooksPath=/dev/null push -q origin main; }
tracked() {   # [value] — a main folder with a pushed .githooks/pre-push and core.hooksPath set
  new_main; hook "$M/.githooks/pre-push"; publish; git -C "$M" config core.hooksPath "${1:-.githooks}"; }
setting() { git -C "$1" config --local --get core.hooksPath; }
push_from() {   # folder — a commit and a push of a branch of its own → P_RC, and the hooks that ran in $RAN
  : > "$RAN"; git -C "$1" checkout -q -b "b$SEQ-$RANDOM"; echo x >> "$1/seed.txt"; git -C "$1" commit -qam x
  git -C "$1" push -q -u origin HEAD 2>/dev/null; P_RC=$?; }
ran() { sort -u "$RAN" | tr '\n' ' ' | sed 's/ $//'; }

# --- create -------------------------------------------------------------------------------------------------
# spectra-scenario: concurrent-session-tree-lock / A push from the clone runs the hook of the main folder / what create does with the hooks of the main folder
tracked; hook "$M/.githooks/pre-commit"; publish; : > "$RAN"
run create 7 --repo-root "$M"
assert_eq "a tracked folder: create prints the clone" "0 $D" "$RC $OUT"
assert_eq "…which has the setting of the main folder" ".githooks" "$(setting "$D")"
assert_eq "…it says so, with the hooks" "hooks: carried — core.hooksPath=.githooks, as in the main folder (pre-commit, pre-push)" "$LINE"
assert_eq "…create itself ran none of them" "" "$(ran)"
push_from "$D"; assert_eq "…a commit and a push from the clone run them" "0 pre-commit pre-push" "$P_RC $(ran)"
tracked; hook "$M/.githooks/pre-push" 1; publish; run create 7 --repo-root "$M"
push_from "$D"; assert_eq "a pre-push that fails stops the push from the clone" "1 pre-push" "$P_RC $(ran)"
tracked ./.githooks/; run create 7 --repo-root "$M"
assert_eq "the value is carried as it is written" "./.githooks/" "$(setting "$D")"
push_from "$D"; assert_eq "…and the hook runs" "pre-push" "$(ran)"
new_main; mkdir -p "$M/.githooks"; echo about > "$M/.githooks/README"; publish; git -C "$M" config core.hooksPath .githooks; run create 7 --repo-root "$M"
assert_eq "a tracked folder without a hook: carried, and it says that none is there" ".githooks hooks: carried — core.hooksPath=.githooks, as in the main folder (no hook in it)" "$(setting "$D") $LINE"
tracked; hook "$M/.githooks/pre-commit"; git -C "$M" add -A; git -C "$M" -c core.hooksPath=/dev/null commit -qm "only here"; run create 7 --repo-root "$M"
assert_eq "one of the hooks is not on origin: carried, and it names that one" \
  "hooks: carried — core.hooksPath=.githooks, as in the main folder (pre-push); not in the clone: pre-commit" "$LINE"

not_carried() {   # name, hook, where the main folder runs it from, reason — after the main folder was arranged
  run create 7 --repo-root "$M"
  assert_eq "$1: create makes the clone all the same" "0 $D" "$RC $OUT"
  assert_eq "$1: the clone has no setting" "" "$(setting "$D")"
  assert_grep "$1: it says which hook does not run in the clone" "hooks: not run in the clone — the main folder runs $2 from $3: " "$LINE"
  assert_grep "$1: …and why" "$4" "$LINE"
}
INSIDE="that is not the path of a folder inside the working tree"
new_main; hook "$WORK/shared$SEQ/pre-push"; git -C "$M" config core.hooksPath "$WORK/shared$SEQ"; not_carried "an absolute path" pre-push "core.hooksPath=$WORK/shared$SEQ" "$INSIDE"
new_main; hook "$WORK/beside$SEQ/pre-push"; git -C "$M" config core.hooksPath "../beside$SEQ"; not_carried "a path that leaves the working tree" pre-push "core.hooksPath=../beside$SEQ" "$INSIDE"
new_main; mkdir -p "$WORK/home$SEQ"; hook "$WORK/home$SEQ/hooks/pre-push"; git -C "$M" config core.hooksPath "~/hooks"
HOME="$WORK/home$SEQ" not_carried "a path in the home folder" pre-push "core.hooksPath=~/hooks" "$INSIDE"
new_main; hook "$M/pre-push"; publish; git -C "$M" config core.hooksPath .; not_carried "the top of the working tree" pre-push "core.hooksPath=." "$INSIDE"
new_main; hook "$M/.git/hooks/pre-push"; git -C "$M" config core.hooksPath .git/hooks; not_carried "a folder in the git directory" pre-push "core.hooksPath=.git/hooks" "$INSIDE"
new_main; hook "$M/.githooks/pre-push"; git -C "$M" config core.hooksPath .githooks; not_carried "a folder git does not track" pre-push "core.hooksPath=.githooks" "git does not track .githooks/pre-push"
# an older husky: the tracked hook reads a file its install step writes and git ignores; with the setting alone every
# commit in the clone would fail
new_main; mkdir -p "$M/.husky/_"; printf '#!/bin/sh\n. "$(dirname "$0")/_/husky.sh"\n' > "$M/.husky/pre-commit"; mode 755 "$M/.husky/pre-commit"
printf '_\n' > "$M/.husky/.gitignore"; publish; echo : > "$M/.husky/_/husky.sh"; git -C "$M" config core.hooksPath .husky
assert_eq "fixture: git shows nothing of the ignored file" "" "$(git -C "$M" status --porcelain)"
not_carried "a tracked folder that holds a file git ignores" pre-commit "core.hooksPath=.husky" "git does not track .husky/_/husky.sh"
push_from "$D"; assert_exit "…and a commit and a push from the clone go through, as before" 0 "$P_RC"
new_main; hook "$M/real/pre-push"; ln -s real "$M/.githooks"; publish; git -C "$M" config core.hooksPath .githooks
not_carried "a folder that is a symbolic link" pre-push "core.hooksPath=.githooks" ".githooks is a symbolic link"
new_main; hook "$M/real/hooks/pre-push"; ln -s real "$M/tools"; publish; git -C "$M" config core.hooksPath tools/hooks
not_carried "a folder below a symbolic link" pre-push "core.hooksPath=tools/hooks" "tools is a symbolic link"
new_main; hook "$M/.githooks/pre-push"; git -C "$M" add -A; git -C "$M" commit -qm "only here"; git -C "$M" config core.hooksPath .githooks
not_carried "a folder that is not on origin" pre-push "core.hooksPath=.githooks" "git tracks no file in that folder in the clone"
new_main; hook "$M/.git/hooks/pre-push"; not_carried "a hook in the git directory, and no setting" pre-push "its own git directory" "a clone does not get the files of a git directory"

# what reaches the clone without this helper is no hook that is missing
new_main; hook "$M/.githooks/pre-push"; publish; git config --global core.hooksPath .githooks; run create 7 --repo-root "$M"
assert_eq "a global setting: nothing is set in the clone" "" "$(setting "$D")"
assert_eq "…it says that the same hooks run" "hooks: same — the clone runs the hooks of the main folder without a setting of its own (pre-push)" "$LINE"
push_from "$D"; assert_eq "…and they do" "pre-push" "$(ran)"
git config --global --unset core.hooksPath
new_main; mkdir -p "$WORK/template$SEQ/hooks"; hook "$WORK/template$SEQ/hooks/pre-push"; hook "$M/.git/hooks/pre-push"
GIT_TEMPLATE_DIR="$WORK/template$SEQ" run create 7 --repo-root "$M"
assert_grep "a hook that init.templateDir puts into both: the same hooks run" "hooks: same — " "$LINE"
run hooks --cwd "$D"; assert_eq "…and there is nothing to say before a push" "0 " "$RC $OUT"
# … but a file of the same name with another content is another hook
new_main; hook "$WORK/shared$SEQ/pre-push"; git -C "$M" config core.hooksPath "$WORK/shared$SEQ"; mkdir -p "$WORK/template$SEQ/hooks"
printf '#!/bin/sh\nexit 0\n' > "$WORK/template$SEQ/hooks/pre-push"; mode 755 "$WORK/template$SEQ/hooks/pre-push"
GIT_TEMPLATE_DIR="$WORK/template$SEQ" run create 7 --repo-root "$M"
assert_grep "a template hook of the same name with another content: the main folder's does not run" "hooks: not run in the clone — the main folder runs pre-push from " "$LINE"

NONE="hooks: none — the main folder runs no git hook"
new_main; printf '#!/bin/sh\n' > "$M/.git/hooks/pre-push.sample"; mode 755 "$M/.git/hooks/pre-push.sample"; mkdir -p "$M/.git/hooks/pre-commit"
run create 7 --repo-root "$M"; assert_eq "only a sample and a folder: no hook" "$NONE" "$LINE"
new_main; hook "$M/.git/hooks/pre-push"; mode 644 "$M/.git/hooks/pre-push"
run create 7 --repo-root "$M"; assert_eq "a file that is not executable: no hook, as for git" "$NONE" "$LINE"
new_main; hook "$M/.git/hooks/pre-push"; git -C "$M" config core.hooksPath ""
run create 7 --repo-root "$M"; assert_eq "an empty setting turns the hooks off" "$NONE" "$LINE"
new_main; hook "$(printf '%s/a\033[31m/pre-push' "$WORK")"
git -C "$M" config core.hooksPath "$(printf '%s/a\033[31m' "$WORK")"; run create 7 --repo-root "$M"
refute_grep "a control character in the value is not printed" "$(printf '\033')" "$ERR"

# a repository with a submodule and a post-checkout in the carried folder: create checks it out before it sets the value
tracked; hook "$M/.githooks/post-checkout"; git_fixture_init "$WORK/sub$SEQ" -b main
echo s > "$WORK/sub$SEQ/s.txt"; git -C "$WORK/sub$SEQ" add s.txt; git -C "$WORK/sub$SEQ" commit -qm s
git config --global protocol.file.allow always; git -C "$M" -c core.hooksPath=/dev/null submodule --quiet add "$WORK/sub$SEQ" lib; publish; : > "$RAN"
run create 7 --repo-root "$M"; assert_eq "a repository with a submodule: create runs no carried hook" "0 s .githooks " "$RC $(cat "$D/lib/s.txt") $(setting "$D") $(ran)"

# a clone that is used again keeps what it has
tracked; run create 7 --repo-root "$M"; git -C "$D" config core.hooksPath mine; run create 7 --repo-root "$M"
assert_eq "used again: a value the person set stays" "mine" "$(setting "$D")"
assert_eq "…and it says that the hook does not run" \
  "hooks: not run in the clone — the main folder runs pre-push from core.hooksPath=.githooks: the clone was there before, and its settings stay as they are" "$LINE"
git -C "$D" config --unset core.hooksPath; run create 7 --repo-root "$M"
assert_eq "used again: a value the person removed is not set again" "" "$(setting "$D")"
git -C "$D" config core.hooksPath .githooks; run create 7 --repo-root "$M"
assert_eq "used again, with the hooks of the main folder" "hooks: kept — the clone was there before and runs the hooks of the main folder (pre-push)" "$LINE"
new_main; run create 7 --repo-root "$M"; run create 7 --repo-root "$M"; assert_eq "used again, and no hook in the main folder" "$NONE" "$LINE"

# --- hooks --cwd ---------------------------------------------------------------------------------------------
# spectra-scenario: concurrent-session-tree-lock / A folder that does not run the hooks is told before the push / what hooks says about a folder
SAYS="hooks: not run here — the main folder runs pre-push from core.hooksPath=.githooks; a commit or a push from this folder goes without it, and git does not say so"
tracked; run create 7 --repo-root "$M"; run hooks --cwd "$D"; assert_eq "the clone runs them: nothing to say" "0 " "$RC $OUT$ERR"
run hooks --cwd "$M"; assert_eq "the main folder: nothing to say" "0 " "$RC $OUT$ERR"
git -C "$M" worktree add -q -b side "$WORK/wt$SEQ" main 2>/dev/null; run hooks --cwd "$WORK/wt$SEQ"; assert_eq "a linked worktree runs them too: nothing to say" "0 " "$RC $OUT$ERR"
git -C "$WORK/wt$SEQ" -c core.hooksPath=/dev/null rm -rq .githooks; run hooks --cwd "$WORK/wt$SEQ"; assert_eq "a linked worktree on a branch without the folder" "0 $SAYS" "$RC $OUT"
git -C "$D" config --unset core.hooksPath; mkdir -p "$D/sub"; run hooks --cwd "$D/sub"
assert_eq "a clone without the setting, asked below its top" "0 $SAYS" "$RC $OUT"
push_from "$D"; assert_eq "…and git runs none there, without a word" "0 " "$P_RC $(ran)"
git -C "$D" config core.hooksPath .githooks; git -C "$D" -c core.hooksPath=/dev/null rm -rq .githooks; run hooks --cwd "$D"
assert_eq "a clone with the setting, on a branch without the folder" "0 $SAYS" "$RC $OUT"
tracked; hook "$M/.githooks/pre-commit"; publish; run create 7 --repo-root "$M"; git -C "$D" config --unset core.hooksPath; run hooks --cwd "$D"
assert_grep "more than one hook: one line names them all" "the main folder runs pre-commit, pre-push from core.hooksPath=.githooks; a commit or a push from this folder goes without them, and git does not say so" "$OUT"
tracked; git clone -q "$O" "$M/.claude/worktrees/rest-8" 2>/dev/null; printf '{"root": "%s"}' "$M" > "$M/.claude/worktrees/rest-8/.git/idd-rest-mark"
run hooks --cwd "$M/.claude/worktrees/rest-8"; assert_eq "a folder of a rest run" "0 $SAYS" "$RC $OUT"
tracked; run create 7 --repo-root "$M" --dir "$WORK/away$SEQ"; D="$OUT"; mv "$M" "$M.moved"; run hooks --cwd "$D"
assert_exit "the main folder is not there: exit 0" 0 "$RC"
assert_grep "…it says that it cannot be told" "hooks: it cannot be told whether the hooks of the main folder run here: $M, the main folder of the clone" "$OUT"
run hooks --cwd "$WORK"; assert_eq "outside a repository: nothing to say" "0 " "$RC $OUT$ERR"
for args in "" "--cwd" "--cwd x y" "--repo-root x"; do run hooks $args; assert_eq "hooks ${args:-without an option}: exit 2, nothing on stdout" "2 " "$RC $OUT"; done

# The three skills that push from such a folder ask before they do
# (the first push line after the call; a comment that names a push does not count)
before_push() {   # name, file with the block, push line
  local at push
  at="$(grep -n 'scripts/idd-clone.py" hooks --cwd' "$2" | head -1 | cut -d: -f1)"; push="$(grep -nF -- "$3" "$2" | grep -v '^[0-9]*: *#' | head -1 | cut -d: -f1)"
  assert_true "$1" "[ -n '$at' ] && [ -n '$push' ] && [ '$at' -lt '$push' ]"
}
block() {   # file, heading → the first bash block below it
  awk -v h="$2" 'index($0, h) == 1 {s=1} s && /^```bash$/{f=1; next} f && /^```$/{exit} f' "$1" > "$WORK/block"; }
ALL="$PLUGIN/skills/idd-all/SKILL.md"; IMPL="$PLUGIN/skills/idd-implement/SKILL.md"; CHAIN="$PLUGIN/skills/idd-all-chain/SKILL.md"
block "$ALL" "### Phase 5: "; cp "$WORK/block" "$WORK/phase5"
awk '/^elif \[ "\$PATH_AXIS" = "PR" \]/{f=1} f' "$WORK/phase5" > "$WORK/pr"
before_push "idd-all Phase 5, the PR path: before the push" "$WORK/pr" 'push --no-follow-tags'
before_push "…and before the push of a rest issue" "$WORK/pr" 'close-stage.py" push'
before_push "…and before the publish gate of a cloud session" "$WORK/pr" 'scripts/publish-gate.sh"'
awk '/^elif \[ "\$PATH_AXIS" = "direct-commit" \]; then/{f=1; next} /^elif \[ "\$PATH_AXIS" = "PR" \]/{f=0} f' "$WORK/phase5" > "$WORK/direct"
assert_output_grep "idd-all Phase 5, the direct-commit path: asked too, before Phase 5c pushes" 'scripts/idd-clone.py" hooks --cwd "$CWD"' "$WORK/direct"
block "$IMPL" "### Step 5.5: "; before_push "idd-implement Step 5.5: before the push" "$WORK/block" 'git push -u origin "$BRANCH"'
block "$CHAIN" "### Phase 3: "; before_push "idd-all-chain Phase 3: before the push" "$WORK/block" 'push -u origin "$CLUSTER_BRANCH"'

# --- cleanup -------------------------------------------------------------------------------------------------
# spectra-scenario: concurrent-session-tree-lock / Cleanup runs no hook of the clone / cleanup of a clone with hooks
for name in reference-transaction post-index-change; do
  tracked; hook "$M/.githooks/$name"; publish; run create 7 --repo-root "$M"
  : > "$RAN"; git -C "$D" update-ref refs/heads/probe HEAD; git -C "$D" update-ref -d refs/heads/probe; git -C "$D" read-tree HEAD
  assert_grep "fixture: $name runs in the clone" "$name" "$(ran)"
  : > "$RAN"; run cleanup 7 --repo-root "$M"
  assert_eq "$name in the carried folder: the clone is removed" "0 removed $D" "$RC $OUT"
  assert_eq "…and the hook did not run" "" "$(ran)"
done

print_summary "idd-clone-hooks"
