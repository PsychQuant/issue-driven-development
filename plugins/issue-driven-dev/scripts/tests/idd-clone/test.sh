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
. "$PLUGIN/scripts/lib/version-under-test.sh"
git_fixture_setup
trap 'git_fixture_cleanup' EXIT
WORK=$(git_fixture_mktemp) || exit 1
RUN_ROOT="$(plugin_under_test "$PLUGIN" "$WORK")" || exit 1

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
assert_grep "with no config in the main folder, it says none was copied" "config: none" "$ERR"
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

# --- the configuration ------------------------------------------------------------
# spec-example: concurrent-session-tree-lock / what happens to the configuration
WHOLE='{ "ci": {"mode":"local","command":"make test"},
  "github_repo":"owner/repo", "pr_policy":"always", "project_tests": {"test_command": "make unit"} }'
new_main; put_ci "$WHOLE"
run create 7 --repo-root "$M"; D="$M/.claude/worktrees/clone-7"
assert_exit "config: create exits 0" 0 "$RC"
assert_true "config: the clone's local.json is the main folder's, byte for byte (#843)" "cmp -s '$M/.claude/.idd/local.json' '$D/.claude/.idd/local.json'"
assert_eq "config: the copy is not writable by group or others" 0 "$(loose "$D/.claude/.idd/local.json")"
for p in .claude .claude/.idd; do
  assert_eq "config: $p in the clone is not writable by group or others" 0 "$(loose "$D/$p")"
done
assert_eq "config: the copy is untracked and ignored in the clone" "" "$(git -C "$D" status --porcelain)"
assert_grep "config: it says the file was copied" "config: copied" "$ERR"
assert_grep "config: … and names the fields it holds" "ci, github_repo, pr_policy, project_tests" "$(printf '%s\n' "$ERR" | grep '^config: ')"
assert_eq "config: one line begins with config:" 1 "$(printf '%s\n' "$ERR" | grep -c '^config: ')"
refute_grep "config: the line does not print a value of the file" "make test" "$ERR"
# the gate reads it there: it finds a config (anything but not-configured) and does not refuse the file
GATE_OUT="$(bash "$PLUGIN/scripts/idd-ci-gate.sh" run --cwd "$D" --commit HEAD 2>&1)"
assert_grep "config: the gate in the clone ran the copied command" "RESULT=" "$GATE_OUT"
refute_grep "config: the gate in the clone does not answer not-configured" "RESULT=not-configured" "$GATE_OUT"
refute_grep "config: the gate in the clone does not refuse the file" "RESULT=error" "$GATE_OUT"
# #843: the project's own test command is read in the clone as in the main folder
plan_shell() { python3 "$PLUGIN/scripts/project-test.py" plan --cwd "$1" --interaction unattended --runner pytest 2>"$WORK/plan-err" \
  | python3 -c 'import json,sys; print(json.load(sys.stdin).get("shell",""))' 2>/dev/null; }
assert_eq "config: fixture — the main folder's plan is its test_command" "make unit" "$(plan_shell "$M")"
assert_eq "config: the clone's plan is the same test_command" "make unit" "$(plan_shell "$D")"
# a file without a ci field is copied too: before, the clone had no config and the walk up refused the test_command
new_main; put_ci '{"github_repo":"owner/repo","project_tests":{"test_command":"make unit"}}'
run create 7 --repo-root "$M"; D="$M/.claude/worktrees/clone-7"
assert_grep "a config without a ci field: copied" "config: copied" "$ERR"
assert_true "a config without a ci field: the clone has the file" "cmp -s '$M/.claude/.idd/local.json' '$D/.claude/.idd/local.json'"
assert_eq "a config without a ci field: the clone's plan is the test_command" "make unit" "$(plan_shell "$D")"
GATE_OUT="$(bash "$PLUGIN/scripts/idd-ci-gate.sh" run --cwd "$D" --commit HEAD 2>&1)"
assert_grep "a config without a ci field: the gate in the clone answers not-configured, as in the main folder" "RESULT=not-configured" "$GATE_OUT"
# a second call keeps the file the clone has
printf '{"pr_policy":"never"}' > "$D/.claude/.idd/local.json"
run create 7 --repo-root "$M"
assert_grep "a reused clone: it says the file was kept" "config: kept" "$ERR"
assert_eq "a reused clone: its file is not written over" '{"pr_policy":"never"}' "$(cat "$D/.claude/.idd/local.json")"
# without a copy the gate answers as before
new_main; run create 8 --repo-root "$M"
GATE_OUT="$(bash "$PLUGIN/scripts/idd-ci-gate.sh" run --cwd "$M/.claude/worktrees/clone-8" --commit HEAD 2>&1)"
assert_grep "no config in the main folder: the gate in the clone answers not-configured, as before" "RESULT=not-configured" "$GATE_OUT"

refused() {   # name, expected reason — after the main folder's config was arranged
  run create 9 --repo-root "$M"; D="$M/.claude/worktrees/clone-9"
  assert_exit "$1: create still exits 0" 0 "$RC"
  assert_grep "$1: says the file was not copied" "config: not copied" "$ERR"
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
# a rule in the repository's own .gitignore wins over the clone's exclude file (review of PR #869)
new_main; put_ci '{"ci":{"command":"true"}}'; printf '!/.claude/\n!/.claude/.idd/\n!/.claude/.idd/local.json\n' > "$M/.gitignore"
git -C "$M" add .gitignore; git -C "$M" commit -qm "un-ignore"; git -C "$M" push -q origin main
refused "a repository that un-ignores the config" "git would not ignore .claude/.idd/local.json"
new_main; put_ci 'not json'
refused "a config that is not JSON" "cannot be read as a JSON object"
new_main; put_ci '{"ci":"make test"}'
refused "a ci field that is not an object" "ci is not an object"
new_main; put_ci '[1, 2]'
refused "a config that is a JSON list" "cannot be read as a JSON object"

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

# an origin given as a path relative to the main folder: git writes the absolute path into the clone, and the second
# call still knows its own clone
new_main; git -C "$M" remote set-url origin "../origin$SEQ.git"
run create 5 --repo-root "$M"
assert_exit "a relative origin: exit 0" 0 "$RC"
run create 5 --repo-root "$M"
assert_exit "a relative origin: the second call reuses the clone" 0 "$RC"
assert_grep "…and says so" "reusing" "$ERR"
git_fixture_init "$WORK/other$SEQ.git" --bare -b main; git -C "$M" remote set-url origin "../other$SEQ.git"
run create 5 --repo-root "$M"
assert_exit "a relative origin that names another repository: exit 4" 4 "$RC"

# the messages never show the user name or the password an origin URL holds
new_main; REAL="$O"
git -C "$M" remote set-url origin "https://someone:S3CRET@127.0.0.1:1/o/r.git"
run create 5 --repo-root "$M"
assert_exit "a URL with a password whose clone fails: exit 3" 3 "$RC"
refute_grep "…the password is not shown" "S3CRET" "$ERR$OUT"
refute_grep "…nor the user name" "someone" "$ERR$OUT"
assert_grep "…the address is" "127.0.0.1:1/o/r.git" "$ERR"
mkdir -p "$M/.claude/worktrees/clone-5"
run create 5 --repo-root "$M"
assert_exit "…something else at the place: exit 4" 4 "$RC"
refute_grep "…the password is not shown there either" "S3CRET" "$ERR$OUT"
rmdir "$M/.claude/worktrees/clone-5"
# a clone that works: a file URL with a user part, which git ignores
git -C "$M" remote set-url origin "file://someone:S3CRET@localhost$REAL"
run create 5 --repo-root "$M"
assert_exit "a clone made from such a URL: exit 0" 0 "$RC"
assert_grep "…the address is shown" "(origin file://localhost" "$ERR"
refute_grep "…the password is not" "S3CRET" "$ERR$OUT"
# what git itself prints can hold the URL too: a stand-in git whose clone fails with it
mkdir -p "$WORK/gitbin"; GIT_REAL="$(command -v git)"
python3 - "$WORK/gitbin/git" "$GIT_REAL" <<'PYG'
import os, sys
with open(sys.argv[1], "w") as fh:
    fh.write('#!/bin/sh\nif [ "$3" = clone ]; then echo "fatal: cannot read $9 (https://other:HIDDEN@example.test/x)" >&2; exit 128; fi\nexec "%s" "$@"\n' % sys.argv[2])
os.chmod(sys.argv[1], 0o755)
PYG
new_main; git -C "$M" remote set-url origin "https://someone:S3CRET@example.test/o/r.git"
PATH="$WORK/gitbin:$PATH" run create 5 --repo-root "$M"
assert_exit "git's own message with the URL: exit 3" 3 "$RC"
assert_grep "…is passed on" "fatal: cannot read" "$ERR"
refute_grep "…without the password of origin" "S3CRET" "$ERR$OUT"
refute_grep "…or of any other URL in it" "HIDDEN" "$ERR$OUT"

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
  assert_grep "$sh: ...and the helper's config line is shown" "config: none" "$S04_OUT"
  SPEC_OUT="$(python3 "$RUN_ROOT/scripts/spec-change.py" preflight --cwd "$S04" --can-write yes 2>&1)"
  assert_grep "$sh: ...where the spec preflight answers" '"status": "' "$SPEC_OUT"
  refute_grep "$sh: ...and does not answer linked-worktree" "linked-worktree" "$SPEC_OUT"
  new_main; git -C "$M" remote remove origin; step04 "$sh" 3 "$M"
  assert_eq "$sh: lock held, no origin → the session stays in the main folder" "$M" "$S04"
  assert_grep "$sh: ...after a warning" "clone escalation failed" "$S04_OUT"
  assert_grep "$sh: ...and the helper's reason" "has no origin" "$S04_OUT"
  new_main; step04 "$sh" 4 "$M"
  assert_eq "$sh: lock unreadable → the session stays in the main folder" "$M" "$S04"
  assert_grep "$sh: ...after a warning" "fail-open" "$S04_OUT"
done

# --- handing the run over to the clone --------------------------------------------
# spec-example: concurrent-session-tree-lock / where the phases after idd-implement run
CS="$PLUGIN/scripts/close-stage.py"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
init_run() {   # dir, issue, path, branch, in-chain
  CLAUDE_CODE_REMOTE= python3 "$CS" init --cwd "$1" --repo owner/repo --issue "$2" --path "$3" --requested-path "$3" --interaction unattended \
    --branch "$4" --default main --review no --in-chain "$5" --stop none --merged-branch delete --rest-root none --rest-token none >/dev/null; }
rec() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2]))' "$1/.claude/.idd/state/idd-all-run-$2.json" "$3"; }
hand() { OUT="$(python3 "$CS" handover --cwd "$1" --issue "$2" --to "$3" 2>"$WORK/err")"; RC=$?; ERR="$(cat "$WORK/err")"; }
jf() { printf '%s' "$OUT" | python3 -c 'import json,sys; print(json.load(sys.stdin)[sys.argv[1]])' "$1"; }
started() {   # path, branch of the run, in-chain: a main folder whose run of #31 has started, and its clone D
  new_main; [ "$2" = main ] || git -C "$M" checkout -q -b "$2"
  init_run "$M" 31 "$1" "$2" "$3"
  bash -c '. "$1" && mark_unattended "$2" idd-all' _ "$PLUGIN/scripts/lib/unattended-state.sh" "$M"
  run create 31 --repo-root "$M"; D="$M/.claude/worktrees/clone-31"
}
unchanged() {   # name: the run is still whole in the main folder and nothing reached the clone
  assert_exit "$1: exit 4" 4 "$RC"; assert_eq "$1: nothing printed" "" "$OUT"
  assert_true "$1: the run and the marker stay" "[ -f '$M/.claude/.idd/state/idd-all-run-31.json' ] && [ -f '$M/.claude/.idd/state/unattended.json' ]"
  assert_true "$1: the clone got none" "[ ! -e '$D/.claude/.idd/state/idd-all-run-31.json' ] && [ ! -e '$D/.claude/.idd/state/unattended.json' ]"
}

started PR idd/31-a no; RUN_ID="$(rec "$M" 31 run_id)"; SINCE="$(rec "$M" 31 created_at)"
hand "$M" 31 "$M"
assert_exit "handover to the same directory: exit 0" 0 "$RC"
assert_eq "…the run stays" "kept" "$(jf run_state)"
assert_eq "…and the branch is the one it is on" "idd/31-a" "$(jf branch)"
git -C "$D" checkout -q -b idd/31-b; echo work > "$D/work.txt"; git -C "$D" add work.txt; git -C "$D" commit -qm work
hand "$M" 31 "$D"
assert_exit "handover to the clone: exit 0" 0 "$RC"
assert_eq "…prints the clone" "$D" "$(jf cwd)"
assert_eq "…and its branch" "idd/31-b" "$(jf branch)"
assert_eq "…and the branch the main folder is left on" "idd/31-a" "$(jf left_on)"
assert_eq "…the run keeps its id" "$RUN_ID" "$(rec "$D" 31 run_id)"
assert_eq "…and its start, so what happened since still counts" "$SINCE" "$(rec "$D" 31 created_at)"
assert_eq "…it names the branch of the clone" "idd/31-b" "$(rec "$D" 31 branch)"
assert_eq "…and the state folder of the clone for CI results" "$(cd "$D/.claude/.idd/state" && pwd -P)" "$(rec "$D" 31 ci_results)"
assert_true "…the main folder holds neither the run nor the marker" "[ ! -e '$M/.claude/.idd/state/idd-all-run-31.json' ] && [ ! -e '$M/.claude/.idd/state/unattended.json' ]"
bash -c '. "$1" && is_unattended "$2"' _ "$PLUGIN/scripts/lib/unattended-state.sh" "$D"
assert_exit "…the clone is marked unattended" 0 $?
assert_eq "…and the clone's status is clean" "" "$(git -C "$D" status --porcelain)"
python3 "$CS" reset --cwd "$D" --issue 31
assert_true "reset in the clone removes the run (Phase 6)" "[ ! -e '$D/.claude/.idd/state/idd-all-run-31.json' ]"

started PR idd/31-a no; hand "$M" 31 "$D"
unchanged "a PR run whose clone is on the default branch"
assert_grep "…the reason names the branch" "the clone is on main" "$ERR"
started PR idd/cluster-x yes; git -C "$D" checkout -q -b idd/31-b; hand "$M" 31 "$D"
unchanged "a run of a chain"
started PR idd/31-a no; git -C "$D" checkout -q -b idd/31-b
echo first > "$M/first.txt"; git -C "$M" add first.txt; git -C "$M" commit -qm first; hand "$M" 31 "$D"
unchanged "a main folder whose branch has commits the clone does not hold"
git -C "$D" fetch -q "$M" idd/31-a; git -C "$D" merge -q FETCH_HEAD; hand "$M" 31 "$D"
assert_exit "…and once the clone holds them: exit 0" 0 "$RC"
started direct-commit topic no; hand "$M" 31 "$D"
unchanged "a direct-commit run on another branch than the clone"
started direct-commit main no; hand "$M" 31 "$D"
assert_exit "a direct-commit run on the default branch: exit 0" 0 "$RC"
assert_eq "…its run moves" "moved" "$(jf run_state)"
started PR idd/31-a no; git -C "$D" checkout -q -b idd/31-b; mkdir -p "$D/.claude/.idd/state"
printf '{"status":"merge-unconfirmed","merge_attempted":true}' > "$D/.claude/.idd/state/idd-all-result-31.json"; hand "$M" 31 "$D"
unchanged "a clone that holds a merge not settled"
started PR idd/31-a no; git -C "$D" checkout -q -b idd/31-b
python3 - "$M/.claude/.idd/state/idd-all-run-31.json" "$M" <<'PYR'
import json, sys
rec = json.load(open(sys.argv[1])); rec["rest_root"] = sys.argv[2]; json.dump(rec, open(sys.argv[1], "w"))
PYR
hand "$M" 31 "$D"; unchanged "an issue of a rest run"
assert_grep "…the reason says so" "rest run" "$ERR"
started PR idd/31-a no; OWN="$M"; DC="$D"; new_main; run create 31 --repo-root "$M"; OTHER="$M/.claude/worktrees/clone-31"
M="$OWN"; D="$OTHER"; hand "$M" 31 "$OTHER"; unchanged "a clone of another main folder"
D="$DC"; hand "$M" 31 "$WORK"; unchanged "a directory that is no such clone"
python3 "$CS" handover --cwd "$M" --issue 31 >/dev/null 2>&1; assert_exit "handover without --to: usage" 64 $?

# The block of idd-all that takes the run over, as written, under bash and zsh
TAKE="$WORK/take.sh"
awk '/^#### 接回實際工作的目錄與 branch/{s=1} s && /^```bash$/{f=1; next} f && /^```$/{exit} f' "$ALL" > "$TAKE"
require "the handover block of idd-all was found" grep -q 'close-stage.py" handover' "$TAKE"
for sh in $SHELLS; do
  started PR idd/31-a no; git -C "$D" checkout -q -b idd/31-b
  f=""; [ "$sh" = zsh ] && f=-f
  { sed "s|^WORKED_IN=\"\".*|WORKED_IN='$D'|" "$TAKE"; echo 'printf "AFTER %s %s\n" "$CWD" "$BRANCH"'; } > "$WORK/take-run.sh"
  T_OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" CWD="$M" N=31 BRANCH=idd/31-a "$sh" $f "$WORK/take-run.sh" 2>&1)"
  assert_grep "$sh: CWD and BRANCH are those of the clone afterwards" "AFTER $D idd/31-b" "$T_OUT"
  T_OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" CWD="$M" N=31 "$sh" $f "$TAKE" 2>&1)"
  assert_exit "$sh: the block stops while WORKED_IN is not filled in" 1 $?
  assert_grep "$sh: …and says so" "verify not started" "$T_OUT"
done
assert_true "idd-all takes the run over before Phase 4" \
  "[ \$(grep -n 'close-stage.py\" handover' '$ALL' | head -1 | cut -d: -f1) -lt \$(grep -n '^### Phase 4: ' '$ALL' | cut -d: -f1) ]"
assert_output_grep "idd-implement ends with the directory and the branch it worked in" '→ worked in: $CWD (branch $(git -C "$CWD" branch --show-current))' "$IMPL"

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

# --- create --dir (#880) --------------------------------------------------------
# spectra-scenario: concurrent-session-tree-lock / A session that may write only in its worktree / what create does with a given place
new_main; git -C "$M" worktree add -q -b side "$WORK/wt$SEQ" main; WT="$(git -C "$WORK/wt$SEQ" rev-parse --show-toplevel)"; put_ci '{"ci":{"command":"true"}}'
WD="$WT/.claude/worktrees/clone-9"
run create 9 --repo-root "$WT" --dir "$WD/"
assert_exit "--dir in a linked worktree: exit 0" 0 "$RC"
assert_eq "…the last line is the place" "$WD" "$OUT"
assert_true "…a repository of its own" "[ -d '$WD/.git' ] && [ \"\$(git -C '$WD' rev-parse --show-toplevel)\" = '$WD' ]"
assert_true "…the main folder's settings came along" "cmp -s '$M/.claude/.idd/local.json' '$WD/.claude/.idd/local.json'"
assert_eq "…the main folder got no clone" "" "$(ls -A "$M/.claude/worktrees" 2>/dev/null)"
assert_eq "…git shows nothing in the worktree" "" "$(git -C "$WT" status --porcelain)"
assert_eq "…and nothing is left next to it" "clone-9" "$(ls -A "$WT/.claude/worktrees")"
run in-clone --cwd "$WD"; assert_eq "in-clone names the main folder" "0 $M" "$RC $OUT"
run in-clone --cwd "$WD" --issue 9; assert_exit "in-clone --issue: the clone of that issue" 0 "$RC"
run in-clone --cwd "$WD" --issue 8; assert_exit "in-clone --issue: another issue" 1 "$RC"
run in-clone --cwd "$WD/.claude" --issue 9; assert_exit "in-clone --issue: not the top of the clone" 1 "$RC"
echo mine > "$WD/mine.txt"
run create 9 --repo-root "$M"; assert_eq "create again without --dir finds it" "0 $WD" "$RC $OUT"
run create 9 --repo-root "$WT" --dir "$WD"; assert_eq "create again with the same --dir reuses it" "0 $WD" "$RC $OUT"
assert_true "…with what was in it" "[ -f '$WD/mine.txt' ]"
run create 9 --repo-root "$M" --dir "$WORK/second$SEQ/c"
assert_exit "another --dir while the issue has a clone: exit 4" 4 "$RC"
assert_grep "…it says where the clone is" "already at $WD" "$ERR"
assert_true "…and makes none" "[ ! -e '$WORK/second$SEQ' ]"
mv "$WD" "$WORK/taken$SEQ"
for more in "" "$WD" "$WORK/second$SEQ/c"; do
  run create 9 --repo-root "$M" ${more:+--dir "$more"}
  assert_exit "the recorded clone is not there now, create ${more:+--dir }${more##*/}: exit 4" 4 "$RC"
  assert_grep "…it names the place" "was put at $WD, and nothing is there now" "$ERR"
  assert_true "…and makes none" "[ ! -e '$WD' ] && [ ! -e '$WORK/second$SEQ' ] && [ ! -e '$M/.claude/worktrees/clone-9' ]"
done
T9="$(cd "$WORK/taken$SEQ" && pwd -P)"; run create 9 --repo-root "$M" --dir "$WORK/taken$SEQ"
assert_eq "it was moved by hand: --dir <where it is now> takes it back" "0 $T9" "$RC $OUT"
assert_true "…with what was in it" "[ -f '$T9/mine.txt' ]"
run in-clone --cwd "$T9" --issue 9; assert_eq "…in-clone knows it there" "0 $M" "$RC $OUT"
run list --repo-root "$T9"; assert_eq "…list too, from inside it" "#9 $T9" "$(printf '%s\n' "$OUT" | cut -f1,2 | tr '\t' ' ')"
run create 9 --repo-root "$M"; assert_eq "…and create without --dir" "0 $T9" "$RC $OUT"
mkdir -p "$M/.claude/worktrees"; mv "$T9" "$M/.claude/worktrees/clone-9"; run create 9 --repo-root "$M"
assert_eq "moved to the usual place: create finds it there" "0 $M/.claude/worktrees/clone-9" "$RC $OUT"
run in-clone --cwd "$OUT" --issue 9; assert_exit "…and in-clone knows it there" 0 "$RC"
assert_eq "…and it is not recorded any more" "" "$(git config --file "$M/.git/idd-clone-places" --get clone.9.dir)"
# the main folder itself was moved: its record goes with it, and the mark still names the old path
run create 16 --repo-root "$M" --dir "$WORK/far$SEQ/c"; F16="$OUT"; echo mine > "$F16/mine.txt"; OLDM="$M"; mv "$M" "$M-moved"
git -C "$WT" status >/dev/null 2>&1; run create 16 --repo-root "$OLDM-moved"
assert_eq "the main folder was moved: create finds the recorded clone" "0 $F16" "$RC $OUT"
run in-clone --cwd "$F16" --issue 16; assert_eq "…and its mark names the main folder where it is now" "0 $OLDM-moved" "$RC $OUT"
run list --repo-root "$OLDM-moved"; assert_grep "…list shows it" "$F16" "$OUT"
mv "$OLDM-moved" "$OLDM"; mv "$F16" "$F16-too"; run create 16 --repo-root "$OLDM" --dir "$F16-too"
assert_eq "the main folder and the clone were both moved: --dir takes it back" "0 $F16-too" "$RC $OUT"
run in-clone --cwd "$F16-too" --issue 16; assert_eq "…and its mark names both places" "0 $OLDM" "$RC $OUT"
new_main; run create 16 --repo-root "$M" --dir "$F16-too"; assert_exit "another main folder does not get it" 4 "$RC"; M="$OLDM"
run create 15 --repo-root "$M" --dir "$WORK/gone$SEQ/c"; rm -rf "$WORK/gone$SEQ"; run create 15 --repo-root "$M"
eval "$(printf '%s\n' "$ERR" | sed -n 's/.*forget it and run this again: //p')"; run create 15 --repo-root "$M"
assert_eq "gone for good: after the command it prints, create makes a new one" "0 $M/.claude/worktrees/clone-15" "$RC $OUT"
run create 9 --repo-root "$M" --dir "$WD"; assert_exit "--dir while the clone is at the usual place: exit 4" 4 "$RC"
run create 10 --repo-root "$M" --dir "$M/.claude/worktrees/clone-10"
assert_eq "--dir at the usual place is the usual place" "0 $M/.claude/worktrees/clone-10" "$RC $OUT"
assert_eq "…and is not recorded as a given one" "" "$(git config --file "$M/.git/idd-clone-places" --get clone.10.dir)"
run create 11 --repo-root "$M" --dir "$WT/loose"
assert_exit "a place git would show in the worktree around it: exit 4" 4 "$RC"
assert_true "…nothing is made there" "[ ! -e '$WT/loose' ]"; assert_grep "…and it says why" "is inside the git repository $WT" "$ERR"
for p in "$M/.claude/worktrees/named" "$WT/.claude/worktrees/clone-12" "$WT/.claude/worktrees/x/clone-11"; do
  run create 11 --repo-root "$M" --dir "$p"; assert_exit "an ignored place, but not clone-<N> of a linked worktree (${p#"$WORK"/}): exit 4" 4 "$RC"
done
run create 11 --repo-root "$M"; C11="$OUT"; run create 12 --repo-root "$M" --dir "$C11/.claude/worktrees/clone-12"
assert_exit "a place in another clone: exit 4" 4 "$RC"; assert_grep "…and it says why" "is inside the clone $C11 and would go with it" "$ERR"
git -C "$M" worktree add -q -b inner "$C11/.claude/worktrees/inner" main; run create 12 --repo-root "$M" --dir "$C11/.claude/worktrees/inner/.claude/worktrees/clone-12"
assert_exit "…also in a linked worktree that is in a clone: exit 4" 4 "$RC"; git -C "$M" worktree remove --force "$C11/.claude/worktrees/inner"; rm -rf "$C11"
git clone -q "$O" "$WORK/foreign$SEQ" 2>/dev/null; run create 11 --repo-root "$M" --dir "$WORK/foreign$SEQ/.claude/worktrees/clone-11"
assert_exit "a place in another checkout: exit 4" 4 "$RC"; assert_true "…nothing is made there" "[ ! -e '$WORK/foreign$SEQ/.claude' ]"
git clone -q --bare "$O" "$WORK/bare$SEQ" 2>/dev/null; run create 11 --repo-root "$M" --dir "$WORK/bare$SEQ/c"; assert_exit "a place in a bare repository: exit 4" 4 "$RC"
printf '!.claude/worktrees/\n' > "$WT/.gitignore"; run create 11 --repo-root "$M" --dir "$WT/.claude/worktrees/clone-11"
assert_exit "a worktree that does not ignore .claude/worktrees: exit 4" 4 "$RC"; assert_grep "…and it says why" "git does not ignore" "$ERR"; rm "$WT/.gitignore"
run create 11 --repo-root "$M" --dir "$M/.git/x"; assert_exit "a place in a git directory: exit 4" 4 "$RC"
mkdir -p "$WORK/full$SEQ"; echo keep > "$WORK/full$SEQ/f"
run create 11 --repo-root "$M" --dir "$WORK/full$SEQ"; assert_exit "a folder that is there and is no clone: exit 4" 4 "$RC"
assert_eq "…it is untouched" "f" "$(ls -A "$WORK/full$SEQ")"
run create 11 --repo-root "$M" --dir "$WORK/a b$SEQ/deep/clone"
assert_exit "outside every repository, in folders that are not there yet: exit 0" 0 "$RC"
assert_eq "…the path is the real one" "$(cd "$WORK/a b$SEQ/deep/clone" && pwd -P)" "$OUT"
run create 12 --repo-root "$M" --dir ""; assert_exit "--dir without a value: exit 2" 2 "$RC"
run create 12 --dir "$WORK/c12"; assert_exit "--dir without --repo-root: exit 2" 2 "$RC"
run cleanup 11 --repo-root "$M" --dir "$OUT"; assert_exit "cleanup takes no --dir: exit 2" 2 "$RC"
mkdir -p "$WORK/plain$SEQ"; ln -s "$WORK/plain$SEQ" "$WORK/lnk$SEQ"; run create 13 --repo-root "$M" --dir "$WORK/lnk$SEQ/c"
assert_eq "a place reached through a link is the real path" "0 $(cd "$WORK/plain$SEQ" && pwd -P)/c" "$RC $OUT"
printf 'not a config [' > "$M/.git/idd-clone-places"; run create 14 --repo-root "$M"; assert_exit "a record that cannot be read: exit 3" 3 "$RC"
assert_true "…and no clone is made" "[ ! -e '$M/.claude/worktrees/clone-14' ]"
# a clone of another checkout of the same origin is not this main folder's (review of #880)
new_main; M1="$M"; A="$WORK/apart$SEQ"; run create 40 --repo-root "$M1" --dir "$A"; A="$OUT"
git clone -q "$O" "$WORK/other$SEQ" 2>/dev/null; M="$(git -C "$WORK/other$SEQ" rev-parse --show-toplevel)"; put_ci '{"ci":{"command":"true"}}'
run create 40 --repo-root "$M" --dir "$A"; assert_exit "the clone of another checkout: exit 4" 4 "$RC"
assert_true "…it got no settings, and no record here names it" "[ ! -e '$A/.claude/.idd/local.json' ] && [ -z \"\$(git config --file '$M/.git/idd-clone-places' --get clone.40.dir)\" ]"
run in-clone --cwd "$A" --issue 40; assert_eq "…and it is still the other checkout's" "0 $M1" "$RC $OUT"
# two sessions, two places, one issue: the first is still cloning when the second is done
new_main; RACE="$WORK/race$SEQ"; mkdir -p "$RACE/bin"; REAL_GIT="$(command -v git)"
printf '#!/usr/bin/env bash\ncase " $* " in *" clone "*) "%s" "$@"; r=$?; : > "%s/at"; i=0; while [ ! -e "%s/go" ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done; exit "$r" ;; esac\nexec "%s" "$@"\n' \
  "$REAL_GIT" "$RACE" "$RACE" "$REAL_GIT" > "$RACE/bin/git"; mode 755 "$RACE/bin/git"
for N in 50 51; do
  second=""; [ "$N" = 51 ] || second="$RACE/two/c"; rm -f "$RACE/at" "$RACE/go"
  ( PATH="$RACE/bin:$PATH" python3 "$SCRIPT" create "$N" --repo-root "$M" --dir "$RACE/one$N/c" >"$RACE/out" 2>"$RACE/err"; echo "$?" > "$RACE/rc" ) &
  i=0; while [ ! -e "$RACE/at" ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done
  run create "$N" --repo-root "$M" ${second:+--dir "$second"}; SECOND="$OUT"; assert_exit "race: the second session gets its clone: exit 0" 0 "$RC"
  : > "$RACE/go"; wait
  assert_eq "race: the first is told that #$N has one: exit 4, stdout empty" "4 " "$(cat "$RACE/rc") $(cat "$RACE/out")"
  assert_grep "race: …and where" "$SECOND" "$(cat "$RACE/err")"
  assert_true "race: …and its folders are gone again" "[ ! -e '$RACE/one$N' ]"
  run create "$N" --repo-root "$M"; assert_eq "race: the clone that is there is the one create finds" "0 $SECOND" "$RC $OUT"
done
# a create that fails leaves no folder it made
new_main; git -C "$M" remote set-url origin "$WORK/none.git"; mkdir -p "$WORK/stay$SEQ"; run create 41 --repo-root "$M" --dir "$WORK/stay$SEQ/x/y/c"
assert_exit "the clone fails: exit 3" 3 "$RC"; assert_eq "…the folders it made are gone, the one that was there stays" "" "$(ls -A "$WORK/stay$SEQ")"
assert_true "…and nothing is recorded" "[ ! -s '$M/.git/idd-clone-places' ]"
# the run is taken over into a clone at a given place as into any other
new_main; git -C "$M" checkout -q -b idd/31-a; init_run "$M" 31 PR idd/31-a no
run create 31 --repo-root "$M" --dir "$WORK/away$SEQ"; D="$OUT"; git -C "$D" checkout -q -b idd/31-b
hand "$M" 31 "$D"; assert_eq "handover to a clone at a given place" "0 $D" "$RC $(jf cwd)"
new_main; init_run "$M" 31 PR main no; run create 32 --repo-root "$M" --dir "$WORK/away$SEQ"; D="$OUT"; git -C "$D" checkout -q -b idd/31-b
hand "$M" 31 "$D"; assert_exit "…the clone of another issue there is refused" 4 "$RC"

print_summary "idd-clone"
