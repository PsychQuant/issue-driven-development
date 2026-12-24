#!/usr/bin/env bash
# linked-worktree-guidance — the texts that tell a person or an agent how to isolate a session (#839).
#
# Since #480 the spec preflight answers `linked-worktree` and stops in a git linked worktree of a repository that
# keeps specs and that the account can write to. #488 moved the automatic isolation of idd-implement Step 0.4 to a
# standalone clone (scripts/idd-clone.py), but several texts still told the reader to open a linked worktree with
# idd-worktree.sh and run an issue there; whoever followed them stopped at the preflight.
#
# The first part checks what the preflight does, so that the list of work a linked worktree is still good for is
# the list the program has. The second part checks the texts.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
. "$HERE/../../lib/version-under-test.sh"  # IDD_TEST_BIN: the Swift version (#744)
git_fixture_setup
trap 'git_fixture_cleanup' EXIT
WORK=$(git_fixture_mktemp) || exit 1
RUN_ROOT="$(plugin_under_test "$PLUGIN" "$WORK")" || exit 1

echo "linked-worktree-guidance: what the preflight answers in a linked worktree"
M="$WORK/main"; git_fixture_init "$M" -b main
git -C "$M" config user.email dev@example.test; git -C "$M" config user.name "Dev Example"
mkdir -p "$M/openspec/specs"; echo seed > "$M/seed.txt"; : > "$M/openspec/specs/.gitkeep"
git -C "$M" add -A; git -C "$M" commit -qm seed
WT="$WORK/wt"; git -C "$M" worktree add -q -b idd/7-x "$WT" main
status() { python3 "$RUN_ROOT/scripts/spec-change.py" preflight --cwd "$1" --can-write "$2" 2>/dev/null \
  | python3 -c 'import json,sys; print(json.load(sys.stdin).get("status"))'; }
# spec-example: idd-worktree-isolation / what the spec preflight answers in a linked worktree
assert_eq "an account that can write, a repository that keeps specs: the preflight stops" linked-worktree "$(status "$WT" yes)"
assert_eq "an account that cannot write: the worktree is not what decides" third-party "$(status "$WT" no)"
mkdir -p "$M/.claude/.idd"; printf '{"spec": "none"}\n' > "$M/.claude/.idd/local.json"
assert_eq "a repository whose owner keeps no specs: the worktree is not what decides" declined "$(status "$WT" yes)"
rm -f "$M/.claude/.idd/local.json"
assert_true "the main folder is not answered linked-worktree" "[ \"\$(status '$M' yes)\" != linked-worktree ]"

echo "linked-worktree-guidance: the texts"
REF="$PLUGIN/references/worktree-isolation.md"; PRFLOW="$PLUGIN/references/pr-flow.md"
PAR="$PLUGIN/references/parallel-orchestration.md"; XCWD="$PLUGIN/references/cross-repo-cwd.md"
IMPL="$PLUGIN/skills/idd-implement/SKILL.md"
section() { awk -v h="$2" 'index($0, h) == 1 {f=1; next} f && /^#{2,3} / {f=0} f' "$1"; }

# spec-example: idd-worktree-isolation / where the texts send a session that needs a folder of its own
WHEN="$(section "$REF" '## Linked worktree 還適用於哪些工作')"
require "the reference has the section that says what a linked worktree is still for" test -n "$WHEN"
assert_grep "…it is a closed list" "封閉列舉" "$WHEN"
assert_grep "…a repository the account cannot write to" 'third-party' "$WHEN"
assert_grep "…a repository whose owner keeps no specs" '"spec": "none"' "$WHEN"
assert_grep "…work that runs no idd-implement, idd-plan or idd-all" '不經過' "$WHEN"
assert_grep "…and everything else goes to a standalone clone" 'idd-clone.py" create' "$WHEN"
TOP="$(sed -n '1,/^## Purpose & Layout/p' "$REF")"
assert_grep "the reference says so before its v1 part" 'Linked worktree 還適用於哪些工作' "$TOP"
CASEB="$(section "$REF" '## Case B Usage Pattern')"
assert_grep "Case B points at the section before its commands" 'Linked worktree 還適用於哪些工作' "$CASEB"
assert_grep "Case B names the clone for a repository that keeps specs" 'idd-clone.py" create' "$CASEB"

ISO="$(section "$PRFLOW" '### Concurrent-session isolation')"
assert_grep "pr-flow: the folder of a second session is a standalone clone" 'scripts/idd-clone.py" create "$N" --repo-root "$CWD"' "$ISO"
refute_grep "pr-flow no longer makes a linked worktree the default" 'Default to an isolated `git worktree`' "$ISO"
refute_grep "pr-flow no longer says the session escalates into a worktree" 'self-escalates into its own worktree' "$ISO"
assert_grep "pr-flow says when a linked worktree still does" 'Linked worktree 還適用於哪些工作' "$ISO"
assert_grep "pr-flow keeps the floor: never clear a shared tree by hand" 'MUST NOT `git stash`' "$ISO"

STEP4="$(grep -F 'A_parallel_safe` issues MAY' "$PAR")"
assert_grep "parallel-orchestration: a parallel-safe issue may get a standalone clone" 'idd-clone.py create' "$STEP4"
refute_grep "…and is no longer offered an idd-worktree.sh worktree" 'MAY acquire an `idd-worktree.sh` worktree' "$(cat "$PAR")"
WHY="$(section "$PAR" '## Why the taxonomy exists')"
assert_grep "parallel-orchestration: the isolation it names is a folder per session, by clone or worktree" 'idd-clone.py' "$WHY"
assert_grep "the taxonomy table no longer says one worktree each" 'one working folder each' "$(cat "$PAR")"

PAT="$(section "$XCWD" '## Parallel Worktree Pattern')$(section "$XCWD" '## Parallel pipelines: a folder for each issue')"
assert_grep "cross-repo-cwd: the example makes a clone" 'idd-clone.py" create 43' "$PAT"
refute_grep "cross-repo-cwd no longer runs an issue in an idd-worktree.sh worktree" 'idd-worktree.sh create 43' "$(cat "$XCWD")"
assert_grep "cross-repo-cwd says when a linked worktree still does" 'Linked worktree 還適用於哪些工作' "$PAT"

S05="$(awk '/^### Step 0\.5/{f=1; next} f && /^### Step /{f=0} f' "$IMPL")"
NOTE="$(printf '%s\n' "$S05" | grep -F 'Concurrent-session isolation (#947)')"
assert_grep "idd-implement Step 0.5: the isolation note names the clone" 'idd-clone.py' "$NOTE"
refute_grep "…and no longer prefers a git worktree" 'Prefer an isolated `git worktree`' "$NOTE"
refute_grep "…and no longer calls idd-worktree.sh the single mechanism" 'Single canonical mechanism' "$NOTE"
ACC="$(printf '%s\n' "$S05" | grep -F 'Worktree-branch acceptance')"
assert_grep "idd-implement Step 0.5: the acceptance note says where such a worktree still works" 'Linked worktree 還適用於哪些工作' "$ACC"
assert_grep "…and that the spec preflight stops elsewhere" 'linked-worktree' "$ACC"
assert_grep "the acceptance clause itself is still there (a branch idd/<N>-… is taken up)" '^idd/${NUMBER}(-|$)' "$S05"

# spectra-scenario: parallel-orchestration / same-file issues are not parallel-safe
# The classification itself is made by the model from this reference; what a program can check is that the
# reference holds the taxonomy the requirement names, and that both of its readers cite it.
TAX="$(section "$PAR" '## Conflict-class taxonomy')"
for class in A_parallel_safe B_resource_serialize C_shared_module_coord D_diagnose_first E_verified_close; do
  assert_eq "the reference's taxonomy table has one row for $class" 1 "$(printf '%s\n' "$TAX" | grep -c "^| \`$class\` |")"
done
assert_grep "the reference says two issues on one file are one serialized group" 'treat them as one serialized group' "$TAX"
for sk in idd-diagnose idd-all; do
  assert_output_grep "$sk cites the reference" 'parallel-orchestration.md' "$PLUGIN/skills/$sk/SKILL.md"
done

# every text that still shows `idd-worktree.sh create` says, in the same file, when it applies
for f in "$REF" "$PRFLOW" "$PAR" "$XCWD" "$IMPL" "$PLUGIN/skills/idd-all/SKILL.md"; do
  if grep -qF 'idd-worktree.sh' "$f" && grep -qE 'idd-worktree\.sh"? create' "$f"; then
    assert_output_grep "$(basename "$(dirname "$f")")/$(basename "$f") says the spec preflight stops in a linked worktree" "linked worktree" "$f"
  fi
done

print_summary "linked-worktree-guidance"
