#!/usr/bin/env bash
# config-source suite (#841) — one check decides whether .claude/.idd/local.json may supply a command, and the
# five readers (idd-ci-gate.sh, project-test.py, verify-round.py, close-stage.py, and lib/configcopy.py for the helpers that make a
# clone) ask it.
#
# Real git, no network. Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
PLUGIN="$(cd "$HERE/../../.." && pwd)"
CHECK="$PLUGIN/scripts/lib/configsource.py"
W=$(git_fixture_mktemp) || exit 1
git config --global user.name t; git config --global user.email t@t

n=0
repo() { # a repository with one commit whose config directory is ignored; R is its root
  n=$((n + 1)); R="$W/r$n"
  git_fixture_init "$R" -b main
  printf '.claude/.idd/\n' > "$R/.gitignore"
  git -C "$R" add -A; git -C "$R" commit -qm init
}
cfg() { mkdir -p "$R/.claude/.idd"; printf '%s' "${1:-{\}}" > "$R/.claude/.idd/local.json"; }
mode_of() { python3 -c 'import os,sys; os.chmod(sys.argv[2], int(sys.argv[1], 8))' "$1" "$2"; }
answer() { OUT="$(python3 "$CHECK" check --root "$R" "$@" 2>&1)"; RC=$?; }
says() { # name, expected line, expected exit
  assert_eq "$1" "$2" "$OUT"; assert_exit "$1: exit" "$3" "$RC"
}

echo "config-source: every condition of the shared check"
# spectra-scenario: local-ci-gate / A reader is given a check that refuses / what the shared check answers
repo; cfg; answer; says "the user's own untracked file" ok 0
repo; answer; says "no .claude" "missing .claude" 1
repo; mkdir -p "$R/.claude"; answer; says "no .claude/.idd" "missing .claude/.idd" 1
repo; mkdir -p "$R/.claude/.idd"; answer; says "no file" "missing .claude/.idd/local.json" 1
repo; mkdir -p "$W/away$n/.idd"; printf '{}' > "$W/away$n/.idd/local.json"; ln -s "$W/away$n" "$R/.claude"; answer
says "a .claude that is a symbolic link" "symlink .claude" 1
repo; mkdir -p "$R/.claude" "$W/away$n"; printf '{}' > "$W/away$n/local.json"; ln -s "$W/away$n" "$R/.claude/.idd"; answer
says "a .claude/.idd that is a symbolic link" "symlink .claude/.idd" 1
repo; mkdir -p "$R/.claude/.idd"; printf '{}' > "$W/away$n.json"; ln -s "$W/away$n.json" "$R/.claude/.idd/local.json"; answer
says "a file that is a symbolic link" "symlink .claude/.idd/local.json" 1
repo; cfg; answer --owner-uid 4294967294; says "another user's" "other-user .claude" 1
repo; cfg; mode_of 664 "$R/.claude/.idd/local.json"; answer; says "a file writable by group" "writable .claude/.idd/local.json" 1
repo; cfg; mode_of 602 "$R/.claude/.idd/local.json"; answer; says "a file writable by others" "writable .claude/.idd/local.json" 1
repo; cfg; mode_of 775 "$R/.claude/.idd"; answer; says "a .claude/.idd writable by group" "writable .claude/.idd" 1
repo; cfg; mode_of 757 "$R/.claude"; answer; says "a .claude writable by others" "writable .claude" 1; mode_of 755 "$R/.claude"
repo; : > "$R/.claude"; answer; says "a .claude that is a file" "not-directory .claude" 1
repo; mkdir -p "$R/.claude/.idd/local.json"; answer; says "a directory in the file's place" "not-regular .claude/.idd/local.json" 1
repo; mkdir -p "$R/.claude/.idd"; mkfifo "$R/.claude/.idd/local.json"; answer; says "a FIFO in the file's place" "not-regular .claude/.idd/local.json" 1
repo; cfg; mkdir "$R/.claude/.git"; answer; says "a .git entry in .claude" "nested-git .claude" 1
repo; cfg; : > "$R/.claude/.idd/.git"; answer; says "a .git entry in .claude/.idd" "nested-git .claude/.idd" 1
repo; cfg; git -C "$R" add -f .claude/.idd/local.json; git -C "$R" commit -qm tracked; answer
says "a tracked file" "tracked .claude/.idd/local.json" 1
# tracked under another letter case: a case-insensitive filesystem serves it as the same file
repo; cfg; BLOB=$(printf '{}' | git -C "$R" hash-object -w --stdin)
git -C "$R" update-index --add --cacheinfo "100644,$BLOB,.claude/.idd/LOCAL.JSON"; answer
says "a file tracked under another letter case" "tracked .claude/.idd/local.json" 1
n=$((n + 1)); SUB="$W/sub$n"; git_fixture_init "$SUB" -b main; : > "$SUB/x"; git -C "$SUB" add -A; git -C "$SUB" commit -qm s
repo; cfg; git -C "$R" update-index --add --cacheinfo "160000,$(git -C "$SUB" rev-parse HEAD),.claude/.idd"; answer
says "a gitlink at .claude/.idd" "submodule .claude/.idd" 1
# git cannot answer: a directory that is no repository
n=$((n + 1)); R="$W/plain$n"; mkdir -p "$R"; cfg; answer; says "git cannot list what is tracked" "git-failed .claude/.idd/local.json" 1
OUT="$(python3 "$CHECK" check 2>/dev/null)"; assert_exit "no --root: usage" 2 $?
OUT="$(python3 "$CHECK" nonsense --root "$W" 2>/dev/null)"; assert_exit "unknown subcommand: usage" 2 $?

echo "config-source: the five readers ask the same check"
# spectra-scenario: local-ci-gate / A reader is given a check that refuses / what each reader does with a refusal
# A plugin copy whose check refuses every file: each reader must then refuse a config that is in fact acceptable.
STUB="$W/plugin-stub"; mkdir -p "$STUB/scripts"
cp -R "$PLUGIN/scripts/lib" "$STUB/scripts/lib"
for f in idd-ci-gate.sh project-test.py idd-clone.py git-ignore-block.sh; do cp "$PLUGIN/scripts/$f" "$STUB/scripts/$f"; done
python3 - "$STUB/scripts/lib/configsource.py" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
marker = "def check(root, uid, run_git):\n"
assert s.count(marker) == 1
open(p, "w").write(s.replace(marker, marker + "    raise Refused('writable', 'refused-by-the-stub')\n"))
PY
repo; cfg '{"ci":{"command":"true"},"project_tests":{"test_command":"make test"}}'; : > "$R/pyproject.toml"
SHA=$(git -C "$R" rev-parse HEAD)
OUT="$(bash "$PLUGIN/scripts/idd-ci-gate.sh" status --cwd "$R" 2>&1)"; assert_exit "fixture: the real gate accepts the config" 0 $?
OUT="$(bash "$STUB/scripts/idd-ci-gate.sh" status --cwd "$R" 2>&1)"; RC=$?
assert_exit "the gate takes the shared check's refusal: exit 4" 4 "$RC"
assert_grep "… and says what the check said" "refused-by-the-stub" "$OUT"
OUT="$(python3 "$PLUGIN/scripts/project-test.py" plan --cwd "$R" --interaction unattended 2>&1)"; assert_exit "fixture: the real project-test.py accepts the config" 0 $?
OUT="$(python3 "$STUB/scripts/project-test.py" plan --cwd "$R" --interaction unattended 2>&1)"; RC=$?
assert_exit "project-test.py takes the shared check's refusal: exit 6" 6 "$RC"
assert_grep "… and says what the check said" "refused-by-the-stub" "$OUT"
git clone -q --bare "$R" "$W/origin$n.git"; git -C "$R" remote add origin "$W/origin$n.git"
OUT="$(python3 "$STUB/scripts/idd-clone.py" create 5 --repo-root "$R" 2>&1)"; RC=$?
assert_exit "idd-clone.py still makes the clone" 0 "$RC"
assert_grep "idd-clone.py takes the shared check's refusal: nothing is copied" "not copied" "$OUT"
assert_grep "… and says what the check said" "refused-by-the-stub" "$OUT"
assert_true "… and the clone has no config" "[ ! -e '$R/.claude/worktrees/clone-5/.claude/.idd/local.json' ]"
cp "$PLUGIN/scripts/verify-round.py" "$PLUGIN/scripts/find-idd-config.sh" "$STUB/scripts/"; cp -R "$PLUGIN/references" "$STUB/references"
wrules() { mkdir -p "$W/round"; rm -f "$W/round"/rules_*; OUT="$(python3 "$1/scripts/verify-round.py" rules --dir "$W/round" --profile prose --cwd "$R" 2>&1)"; RC=$?; }
repo; cfg '{"verify_forbidden":["make deploy"]}'
wrules "$PLUGIN"; assert_exit "fixture: the real verify-round.py accepts the config" 0 "$RC"
wrules "$STUB"; assert_exit "verify-round.py takes the shared check's refusal of a file with verify_forbidden: exit 2" 2 "$RC"
assert_grep "… and says what the check said" "refused-by-the-stub" "$OUT"
assert_true "… and no rules are written" "[ -z \"\$(ls '$W/round')\" ]"
cfg '{"ci":{"command":"true"}}'; wrules "$STUB"; assert_exit "… of a file without it: passed over" 0 "$RC"; assert_grep "… and named" "is not read for verify_forbidden" "$OUT"
# close-stage.py: no workflow is named then; what its run makes of that is in ../close-stage/scenarios.sh (#983)
cp "$PLUGIN/scripts/close-stage.py" "$STUB/scripts/"
not_publishing() { OUT="$(python3 -c 'import importlib.util as u, sys
s = u.spec_from_file_location("close_stage", sys.argv[1]); m = u.module_from_spec(s); s.loader.exec_module(m); named, path, why = m.not_publishing(sys.argv[2])
print(*named, path.replace(sys.argv[3], "MAIN"), why.replace(sys.argv[3], "MAIN"), sep="|")' "$1/scripts/close-stage.py" "$R" "$(cd "$MAIN" && pwd -P)" 2>&1)"; }
GATE_REPO="$R"; repo; MAIN="$R"; cfg '{"not_publishing":[".github/workflows/test.yml"]}'
not_publishing "$PLUGIN"; assert_eq "fixture: the real close-stage.py accepts the config" ".github/workflows/test.yml|MAIN/.claude/.idd/local.json|" "$OUT"
not_publishing "$STUB"; assert_eq "close-stage.py takes the shared check's refusal: no workflow is named, and it says why" "MAIN/.claude/.idd/local.json|MAIN/refused-by-the-stub is writable by group or others" "$OUT"
cfg '{"not_publishing":[".github/workflows/README.md"]}'; not_publishing "$PLUGIN"   # the reason of a stop can name such a file too
assert_eq "close-stage.py takes every file below .github/workflows" ".github/workflows/README.md|MAIN/.claude/.idd/local.json|" "$OUT"; cfg '{"not_publishing":[".github/workflows/test.yml"]}'
git -C "$R" worktree add -q "$W/linked$n" -b "linked$n" 2> /dev/null; R="$W/linked$n"
not_publishing "$PLUGIN"; assert_eq "… in a linked worktree the file is that of the main working tree" ".github/workflows/test.yml|MAIN/.claude/.idd/local.json|" "$OUT"
repo; MAIN="$R"; not_publishing "$PLUGIN"; assert_eq "… no file is no reason to speak of one" "MAIN/.claude/.idd/local.json|" "$OUT"
R="$GATE_REPO"
# the closed list of the specification is the code's: who asks the module, tests apart
assert_eq "no other program asks the check" "scripts/close-stage.py scripts/idd-ci-gate.sh scripts/lib/configcopy.py scripts/project-test.py scripts/verify-round.py " \
  "$(cd "$PLUGIN" && grep -rlE '(configsource|source|configcopy)\.(check|untracked)\(' scripts --include=*.py --include=*.sh | grep -v '^scripts/tests/' | LC_ALL=C sort | tr '\n' ' ')"
# without the module beside it the gate checks nothing, so it runs nothing
rm -f "$STUB/scripts/lib/configsource.py"
OUT="$(bash "$STUB/scripts/idd-ci-gate.sh" status --cwd "$R" 2>&1)"; assert_exit "the gate without the shared check: exit 4" 4 $?

echo "config-source: the gate's three further conditions are not project-test.py's"
# spec-example: project-test-policy / the gate's further conditions and test_command
plan() { OUT="$(python3 "$PLUGIN/scripts/project-test.py" plan --cwd "$1" --interaction unattended 2>&1)"; RC=$?; }
shell_of() { printf '%s' "$OUT" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("shell",""))' 2>/dev/null; }
gate() { OUT="$(bash "$PLUGIN/scripts/idd-ci-gate.sh" status --cwd "$1" 2>&1)"; RC=$?; }
BOTH='{"ci":{"command":"true"},"project_tests":{"test_command":"make here"}}'
# 1. a filter or an include in the clone's own git config: it guards the gate's checkout
repo; cfg "$BOTH"; git -C "$R" config filter.x.smudge cat
gate "$R"; assert_exit "a filter in the clone's git config: the gate refuses" 4 "$RC"
plan "$R"; assert_exit "a filter in the clone's git config: plan answers" 0 "$RC"; assert_eq "… with the command" "make here" "$(shell_of)"
# 2. a git directory kept apart: the gate wants the ordinary <root>/.git
n=$((n + 1)); R="$W/apart$n"; mkdir -p "$R"; git_fixture_init "$R" -b main "--separate-git-dir=$W/apart$n.git"
printf '.claude/.idd/\n' > "$R/.gitignore"; git -C "$R" add -A; git -C "$R" commit -qm init; cfg "$BOTH"
gate "$R"; assert_exit "--separate-git-dir: the gate refuses" 4 "$RC"
plan "$R"; assert_exit "--separate-git-dir: plan answers" 0 "$RC"; assert_eq "… with the command" "make here" "$(shell_of)"
# 3. a linked worktree: the gate reads the main work tree's config, plan the config of the work tree it is in
repo; cfg '{"ci":{"command":"true"},"project_tests":{"test_command":"make main"}}'; MAIN="$R"
git -C "$MAIN" worktree add -q "$W/linked$n" -b side; R="$W/linked$n"; cfg '{"project_tests":{"test_command":"make linked"}}'
gate "$R"; assert_exit "a linked worktree: the gate answers from the main work tree's config" 0 "$RC"
plan "$R"; assert_exit "a linked worktree: plan answers" 0 "$RC"; assert_eq "… from the work tree's own config" "make linked" "$(shell_of)"
rm -f "$R/.claude/.idd/local.json"; plan "$R"
assert_true "a linked worktree without a config of its own: the main work tree's test_command is not taken" "[ '$(shell_of)' != 'make main' ]"

print_summary "config-source"
