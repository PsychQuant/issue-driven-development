#!/usr/bin/env bash
# idd-clone — scripts/idd-clone.py (#488): the standalone clone idd-implement Step 0.4 works in when another live
# session holds the tree lock. A linked worktree cannot be used there: Spectra run in one writes into the main
# working tree, and the spec preflight stops.
#
# Self-contained: throwaway repositories, a bare repository as origin, no network.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SCRIPT="$PLUGIN/scripts/idd-clone.py"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
trap 'git_fixture_cleanup' EXIT
WORK=$(git_fixture_mktemp) || exit 1

echo "idd-clone: the standalone clone of a second session"

# A main folder with an origin, and one pushed commit.
SEQ=0
new_main() {   # sets M (the main folder) and O (its origin)
  SEQ=$((SEQ + 1))
  O="$WORK/origin$SEQ.git"; M="$WORK/main$SEQ"
  git_fixture_init "$O" --bare -b main
  git_fixture_init "$M" -b main
  git -C "$M" config user.email dev@example.test
  git -C "$M" config user.name "Dev Example"
  git -C "$M" remote add origin "$O"
  echo seed > "$M/seed.txt"; git -C "$M" add seed.txt; git -C "$M" commit -qm seed
  git -C "$M" push -q origin main
  M="$(git -C "$M" rev-parse --show-toplevel)"
}
run() { OUT="$(python3 "$SCRIPT" "$@" 2>"$WORK/err")"; RC=$?; ERR="$(cat "$WORK/err")"; }
mode() { python3 -c 'import os,sys; os.chmod(sys.argv[2], int(sys.argv[1], 8))' "$1" "$2"; }
loose() { python3 -c 'import os,sys; print(os.lstat(sys.argv[1]).st_mode & 0o022)' "$1"; }
put_ci() { mkdir -p "$M/.claude/.idd"; printf '%s' "$1" > "$M/.claude/.idd/local.json"; mode 600 "$M/.claude/.idd/local.json"; }

# --- create -----------------------------------------------------------------
new_main
echo local-only > "$M/local.txt"; git -C "$M" add local.txt; git -C "$M" commit -qm "local only"
run create 488 --repo-root "$M"
D="$M/.claude/worktrees/clone-488"
assert_exit "create exits 0" 0 "$RC"
assert_eq "the last line of stdout is the directory" "$D" "$(printf '%s\n' "$OUT" | tail -1)"
assert_true "the directory has a git directory of its own (not a linked worktree)" "[ -d '$D/.git' ] && [ ! -L '$D/.git' ]"
assert_eq "git names the directory as its own top" "$D" "$(git -C "$D" rev-parse --show-toplevel)"
assert_eq "its git directory is its own, not the main folder's" "$D/.git" "$(git -C "$D" rev-parse --absolute-git-dir)"
assert_eq "the main folder lists no linked worktree for it" 1 "$(git -C "$M" worktree list | wc -l | tr -d ' ')"
assert_eq "its origin is the origin of the main folder" "$O" "$(git -C "$D" remote get-url origin)"
assert_eq "it is on the default branch" main "$(git -C "$D" symbolic-ref --short HEAD)"
assert_eq "it starts from what origin has (a commit only in the main folder is not in it)" \
  "$(git -C "$O" rev-parse main)" "$(git -C "$D" rev-parse HEAD)"
assert_true "it borrows no objects from the main folder (dissociated)" "[ ! -s '$D/.git/objects/info/alternates' ]"
assert_eq "user.name is carried" "Dev Example" "$(git -C "$D" config --local user.name)"
assert_eq "user.email is carried" "dev@example.test" "$(git -C "$D" config --local user.email)"
assert_true "the main folder ignores the directory" "git -C '$M' check-ignore -q .claude/worktrees/clone-488/"
assert_true "the main folder got no .gitignore" "[ ! -e '$M/.gitignore' ]"
assert_eq "the main folder's status shows nothing new" "" "$(git -C "$M" status --porcelain)"
for p in .claude/.idd/state/x .claude/worktrees/x .claude/.idd/tree-lock .claude/.idd/local.json; do
  assert_true "the clone ignores $p" "git -C '$D' check-ignore -q '$p'"
done
assert_grep "with no config in the main folder, it says no ci was copied" "ci: none" "$ERR"
assert_true "…and writes no local.json" "[ ! -e '$D/.claude/.idd/local.json' ]"

# the mark, and in-clone
run in-clone --cwd "$D"; assert_exit "in-clone: 0 in the directory" 0 "$RC"
assert_eq "in-clone prints the main folder" "$M" "$OUT"
mkdir -p "$D/sub"; run in-clone --cwd "$D/sub"; assert_exit "in-clone: 0 below the directory" 0 "$RC"
rmdir "$D/sub"
run in-clone --cwd "$M"; assert_exit "in-clone: 1 in the main folder" 1 "$RC"
run in-clone --cwd "$WORK"; assert_exit "in-clone: 1 outside a repository" 1 "$RC"
run in-clone; assert_exit "in-clone without --cwd: exit 2" 2 "$RC"

# idempotent
echo wip > "$D/wip.txt"
run create 488 --repo-root "$M"
assert_exit "create again exits 0" 0 "$RC"
assert_eq "create again prints the same directory" "$D" "$(printf '%s\n' "$OUT" | tail -1)"
assert_true "create again keeps what is in it" "[ -f '$D/wip.txt' ]"
assert_grep "create again says it reuses the directory" "reusing" "$ERR"

# --- the ci field -------------------------------------------------------------
# spec-example: concurrent-session-tree-lock / what happens to the ci field
new_main; put_ci '{"ci":{"mode":"local","command":"make test"},"github_repo":"owner/repo","pr_policy":"always"}'
run create 7 --repo-root "$M"; D="$M/.claude/worktrees/clone-7"
assert_exit "ci: create exits 0" 0 "$RC"
assert_eq "ci: the clone's local.json holds the ci field and nothing else" '{"ci":{"command":"make test","mode":"local"}}' \
  "$(python3 -c 'import json,sys; print(json.dumps(json.load(open(sys.argv[1])), sort_keys=True, separators=(",", ":")))' "$D/.claude/.idd/local.json")"
assert_eq "ci: the copy is not writable by group or others" 0 "$(loose "$D/.claude/.idd/local.json")"
for p in .claude .claude/.idd; do
  assert_eq "ci: $p in the clone is not writable by group or others" 0 "$(loose "$D/$p")"
done
assert_eq "ci: the copy is untracked and ignored in the clone" "" "$(git -C "$D" status --porcelain)"
assert_grep "ci: it says the field was copied" "ci: copied" "$ERR"
# the gate reads it there: it finds a config (anything but not-configured) and does not refuse the file
GATE_OUT="$(bash "$PLUGIN/scripts/idd-ci-gate.sh" run --cwd "$D" --commit HEAD 2>&1)"
assert_grep "ci: the gate in the clone ran the copied command" "RESULT=" "$GATE_OUT"
refute_grep "ci: the gate in the clone does not answer not-configured" "RESULT=not-configured" "$GATE_OUT"
refute_grep "ci: the gate in the clone does not refuse the file" "RESULT=error" "$GATE_OUT"
# without a copy the gate answers as before
new_main; run create 8 --repo-root "$M"
GATE_OUT="$(bash "$PLUGIN/scripts/idd-ci-gate.sh" run --cwd "$M/.claude/worktrees/clone-8" --commit HEAD 2>&1)"
assert_grep "no config in the main folder: the gate in the clone answers not-configured, as before" "RESULT=not-configured" "$GATE_OUT"

refused() {   # name, expected reason — after the main folder's config was arranged
  run create 9 --repo-root "$M"; D="$M/.claude/worktrees/clone-9"
  assert_exit "$1: create still exits 0" 0 "$RC"
  assert_grep "$1: says the field was not copied" "ci: not copied" "$ERR"
  assert_grep "$1: names the reason" "$2" "$ERR"
  assert_true "$1: the clone has no untracked local.json" "[ -z \"\$(git -C '$D' ls-files --others -- .claude/.idd/local.json)\" ] && [ -z \"\$(git -C '$D' ls-files --others --ignored --exclude-standard -- .claude/.idd/local.json)\" ]"
}
new_main; put_ci '{"ci":{"command":"true"}}'; git -C "$M" add -f .claude/.idd/local.json; git -C "$M" commit -qm tracked; git -C "$M" push -q origin main
refused "a tracked config" "tracked"
new_main; put_ci '{"ci":{"command":"true"}}'; mode 664 "$M/.claude/.idd/local.json"
refused "a config writable by group" "writable by group or others"
new_main; put_ci '{"ci":{"command":"true"}}'; mode 775 "$M/.claude/.idd"
refused "a config folder writable by group" "writable by group or others"
new_main; mkdir -p "$M/.claude/.idd" "$WORK/elsewhere"; printf '{"ci":{"command":"true"}}' > "$WORK/elsewhere/local.json"
ln -s "$WORK/elsewhere/local.json" "$M/.claude/.idd/local.json"
refused "a config that is a symbolic link" "symbolic link"
new_main; mkdir -p "$WORK/idd-elsewhere"; printf '{"ci":{"command":"true"}}' > "$WORK/idd-elsewhere/local.json"; mkdir -p "$M/.claude"
ln -s "$WORK/idd-elsewhere" "$M/.claude/.idd"
refused "a config folder that is a symbolic link" "symbolic link"
new_main; put_ci 'not json'
refused "a config that is not JSON" "cannot be read as a JSON object"
new_main; put_ci '{"ci":"make test"}'
refused "a ci field that is not an object" "ci is not an object"
new_main; put_ci '{"github_repo":"owner/repo"}'
run create 9 --repo-root "$M"
assert_grep "a config without a ci field: none" "ci: none" "$ERR"
assert_true "a config without a ci field: the clone has no local.json" "[ ! -e '$M/.claude/worktrees/clone-9/.claude/.idd/local.json' ]"

# --- what stops create ----------------------------------------------------------
# spec-example: concurrent-session-tree-lock / what stops create
new_main; git -C "$M" remote remove origin
run create 5 --repo-root "$M"
assert_exit "no origin: exit 3" 3 "$RC"
assert_true "no origin: nothing is left at the place" "[ ! -e '$M/.claude/worktrees/clone-5' ]"
assert_eq "no origin: stdout is empty" "" "$OUT"

new_main; mkdir -p "$M/.claude/worktrees/clone-5"; echo x > "$M/.claude/worktrees/clone-5/file"
run create 5 --repo-root "$M"
assert_exit "something else at the place: exit 4" 4 "$RC"
assert_true "something else at the place: it is left as it was" "[ -f '$M/.claude/worktrees/clone-5/file' ]"
assert_eq "something else at the place: stdout is empty" "" "$OUT"

new_main; mkdir -p "$M/.claude" "$WORK/away"; ln -s "$WORK/away" "$M/.claude/worktrees"
run create 5 --repo-root "$M"
assert_exit "a linked .claude/worktrees: exit 4" 4 "$RC"
assert_true "a linked .claude/worktrees: nothing was written through the link" "[ -z \"\$(ls -A '$WORK/away')\" ]"

# a clone of another repository at the place is not reused
new_main; M1="$M"; new_main
mkdir -p "$M1/.claude/worktrees"; git clone -q "$O" "$M1/.claude/worktrees/clone-5" 2>/dev/null
run create 5 --repo-root "$M1"
assert_exit "a clone of another origin at the place: exit 4" 4 "$RC"

new_main
for bad in 0 -1 1x "" 01; do
  run create "$bad" --repo-root "$M"; assert_exit "issue '$bad' is refused: exit 2" 2 "$RC"
done
run create 5; assert_exit "create without --repo-root: exit 2" 2 "$RC"
run nothing; assert_exit "an unknown subcommand: exit 2" 2 "$RC"
run create 5 --repo-root "$WORK"; assert_exit "--repo-root outside a repository: exit 3" 3 "$RC"

# from a linked worktree of the main folder, the clone still goes below the main folder
new_main; git -C "$M" worktree add -q "$WORK/linked$SEQ" -b side 2>/dev/null
run create 6 --repo-root "$WORK/linked$SEQ"
assert_exit "from a linked worktree: exit 0" 0 "$RC"
assert_eq "from a linked worktree: the directory is below the main folder" "$M/.claude/worktrees/clone-6" "$(printf '%s\n' "$OUT" | tail -1)"

# --- the skills -------------------------------------------------------------------
IMPL="$PLUGIN/skills/idd-implement/SKILL.md"
STEP04="$(awk '/^### Step 0\.4:/{f=1} /^### Step 0\.5:/{f=0} f' "$IMPL")"
assert_grep "idd-implement Step 0.4 makes the clone with idd-clone.py" 'scripts/idd-clone.py" create "$NUMBER" --repo-root "$CWD"' "$STEP04"
refute_grep "idd-implement Step 0.4 no longer makes a linked worktree" 'idd-worktree.sh" create' "$STEP04"
refute_grep "idd-implement Step 0.4 does not hide what the helper says" '--repo-root "$CWD" 2>/dev/null' "$STEP04"
refute_grep "idd-implement Step 0.4 no longer says a spec issue cannot be isolated" "不能在 linked worktree 裡做" "$STEP04"
# The block of Step 0.4, run as written, under bash and zsh, against a stand-in tree lock that answers as told.
# spec-example: concurrent-session-tree-lock / where Step 0.4 leaves the session
BLOCK="$WORK/step04.sh"
awk '/^### Step 0\.4:/{s=1} s && /^```bash$/{f=1; next} f && /^```$/{exit} f' "$IMPL" > "$BLOCK"
require "the Step 0.4 block was found" grep -q 'idd-tree-lock.sh' "$BLOCK"
echo 'printf "CWD=%s\n" "$CWD"' >> "$BLOCK"
ROOT="$WORK/plugin-root"; mkdir -p "$ROOT/scripts"
cp "$SCRIPT" "$ROOT/scripts/idd-clone.py"; cp -R "$PLUGIN/scripts/lib" "$ROOT/scripts/lib"; cp "$PLUGIN/scripts/git-ignore-block.sh" "$ROOT/scripts/"
printf '#!/usr/bin/env bash\nexit "${LOCK_ANSWER:-0}"\n' > "$ROOT/scripts/idd-tree-lock.sh"
step04() {   # shell, lock answer, main folder → S04 (the CWD line), S04_OUT (everything)
  local f=""; [ "$1" = zsh ] && f=-f
  S04_OUT="$(cd "$3" && LOCK_ANSWER="$2" CLAUDE_PLUGIN_ROOT="$ROOT" CWD="$3" NUMBER=31 "$1" $f "$BLOCK" 2>&1)"
  S04="$(printf '%s\n' "$S04_OUT" | sed -n 's/^CWD=//p')"
}
SHELLS="bash zsh"
require "zsh is installed (the block is checked under bash and zsh)" command -v zsh
command -v zsh >/dev/null 2>&1 || SHELLS="bash"
for sh in $SHELLS; do
  new_main; step04 "$sh" 0 "$M"
  assert_eq "$sh: lock acquired → the session stays in the main folder" "$M" "$S04"
  assert_true "$sh: ...and no clone is made" "[ ! -e '$M/.claude/worktrees' ]"
  step04 "$sh" 3 "$M"
  assert_eq "$sh: lock held → the session works in the clone" "$M/.claude/worktrees/clone-31" "$S04"
  assert_grep "$sh: ...and the helper's ci line is shown" "ci: none" "$S04_OUT"
  SPEC_OUT="$(python3 "$PLUGIN/scripts/spec-change.py" preflight --cwd "$S04" --can-write yes 2>&1)"
  refute_grep "$sh: ...where the spec preflight does not answer linked-worktree" "linked-worktree" "$SPEC_OUT"
  new_main; git -C "$M" remote remove origin; step04 "$sh" 3 "$M"
  assert_eq "$sh: lock held, no origin → the session stays in the main folder" "$M" "$S04"
  assert_grep "$sh: ...after a warning" "clone escalation failed" "$S04_OUT"
  assert_grep "$sh: ...and the helper's reason" "has no origin" "$S04_OUT"
  new_main; step04 "$sh" 4 "$M"
  assert_eq "$sh: lock unreadable → the session stays in the main folder" "$M" "$S04"
  assert_grep "$sh: ...after a warning" "fail-open" "$S04_OUT"
done

VERIFY="$PLUGIN/skills/idd-verify/SKILL.md"
STEP5D="$(awk '/^#### Step 5d:/{f=1; next} f && /^#{2,4} /{f=0} f' "$VERIFY")"
assert_grep "idd-verify Step 5d asks whether the run is in a clone" 'scripts/idd-clone.py" in-clone --cwd "$REPO_PATH"' "$STEP5D"
assert_grep "idd-verify Step 5d says in one line that nothing was recorded" "routing outcome not recorded: this run is in a standalone clone" "$STEP5D"
REF="$PLUGIN/references/worktree-isolation.md"
assert_output_grep "the reference says spectra is called from inside the clone" 'cd "$CWD"' "$REF"
assert_output_grep "the reference names the helper" "scripts/idd-clone.py" "$REF"
# the clone is made the way rest mode makes its own
for f in "$SCRIPT" "$PLUGIN/scripts/rest-queue.py"; do
  assert_output_grep "$(basename "$f") clones with --reference-if-able" '"--reference-if-able"' "$f"
  assert_output_grep "$(basename "$f") clones with --dissociate" '"--dissociate"' "$f"
done

print_summary "idd-clone"
