#!/usr/bin/env bash
# test.sh — Stage 4.5 #55 carve-out refactor onto git-ignore-block.sh (#192 task 2).
#
# #55's add-exception case was refactored to call the shared helper. This test
# runs that branch of the skill (migration awk + bare-.claude sed + helper call)
# against throwaway repos and asserts:
#   - behavior-equivalence: issue-runs becomes trackable, sibling .claude/ stays ignored
#   - one-time migration: a pre-#192 OLD-format #55 block is stripped (no duplicate)
#   - user content preserved
#   - idempotent on re-run
#
# Usage: bash test.sh   (exit 0 = all pass)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

new_repo() {
  local d; d="$(git_fixture_mktemp)" || exit 1
  git_fixture_init "$d" -b main
  git -C "$d" config user.email t@t.t
  git -C "$d" config user.name t
  git -C "$d" rev-parse --show-toplevel
}
TMPDIRS=()
mk() { local r; r="$(new_repo)" || exit 1; TMPDIRS+=("$r"); printf '%s' "$r"; }
cleanup() { for d in "${TMPDIRS[@]:-}"; do [ -n "${d:-}" ] && rm -rf "$d"; done; }
trap 'cleanup; git_fixture_cleanup' EXIT

NEW_SENTINEL="# >>> IDD jsonl run-log carve-out (#55) >>>"
OLD_MARKER="# IDD multi-finding run log carve-out (idd-issue Stage 4.5, #55)"

# The add-exception branch, cut out of the skill and run as written (#825; it used to be a copy of it).
SKILL="$HERE/../../../skills/idd-issue/SKILL.md"
W45="$(git_fixture_mktemp)" || exit 1; TMPDIRS+=("$W45")
awk '/^    GITIGNORE_FILE="\.gitignore"$/ { on = 1 } on && /^    ;;$/ { exit } on { print }' "$SKILL" > "$W45/branch.sh"
require "the add-exception branch was found" grep -q 'git-ignore-block.sh' "$W45/branch.sh"
printf '%s\n' 'JSONL_GITIGNORE_DECISION=add-exception' > "$W45/run.sh"
cat "$W45/branch.sh" >> "$W45/run.sh"
printf '%s\n' '[ "$JSONL_GITIGNORE_DECISION" = add-exception ]' >> "$W45/run.sh"
PLUGIN_ROOT_45="$(cd "$HERE/../../.." && pwd)"
RUN_SHELL=bash
apply_stage45_carveout() { # path of the .gitignore → 0, or 1 when the branch fell back to skip-commit
  local f=""; [ "$RUN_SHELL" = zsh ] && f=-f
  ( cd "$(dirname "$1")" && CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT_45" "$RUN_SHELL" $f "$W45/run.sh" )
}

# --- Test 1: fresh .gitignore with .claude/ → carve-out makes run-log trackable
R="$(mk)" || exit 1; G="$R/.gitignore"
printf '.claude/\n' > "$G"
require "fresh precheck: run-log ignored before" git -C "$R" check-ignore -q .claude/.idd/issue-runs/x.jsonl
apply_stage45_carveout "$G"
refute  "fresh: run-log now trackable"           git -C "$R" check-ignore -q .claude/.idd/issue-runs/x.jsonl
require "fresh: sibling .claude/other still ignored" git -C "$R" check-ignore -q .claude/other/y
refute  "fresh: bare .claude/ line removed"      grep -qxF ".claude/" "$G"

# --- Test 1b: what the carve-out does for each rule that ignores the run log (#952) ---
# The branch does not look whether it worked: it ends with add-exception in every row, also where the run log is
# still ignored. Those rows are limits of today, not wishes.
seen() { if git -C "$R" check-ignore -q "$1"; then echo ignored; else echo seen; fi; }
neighbours() { # file, its text, a skill before, a file of a .claude/ below a folder before, the run log afterwards
  R="$(mk)" || exit 1; printf '%s\n' "$2" > "$R/$1"
  local what="$1: $(printf '%s' "$2" | tail -1)"
  assert_eq "$what: the run log is ignored, a skill is $3, a file in pkg/a/.claude/ $4" "ignored $3 $4" \
    "$(seen .claude/.idd/issue-runs/x.jsonl) $(seen .claude/skills/new/SKILL.md) $(seen pkg/a/.claude/settings.local.json)"
  apply_stage45_carveout "$R/.gitignore"; RC=$?
  assert_eq "$what: afterwards the run log is $5, the skill ignored, the file in pkg/a/.claude/ seen; the branch ends with add-exception" "$5 ignored seen 0" \
    "$(seen .claude/.idd/issue-runs/x.jsonl) $(seen .claude/skills/new/SKILL.md) $(seen pkg/a/.claude/settings.local.json) $RC"
  assert_eq "$what: no line for the whole folder is left in .gitignore" "" "$(grep -xE '\.claude/?' "$R/.gitignore")"
}
# spectra-scenario: git-ignore-block-writer-helper / The run log is ignored in the user's own repository / the run log and its neighbours
neighbours .gitignore        '.claude/'      ignored ignored seen
neighbours .gitignore        '.claude'       ignored ignored seen
neighbours .git/info/exclude '.claude/'      ignored ignored seen
neighbours .gitignore        '.claude/.idd/' seen    seen    seen
neighbours .gitignore        '*.jsonl'       seen    seen    ignored
neighbours .gitignore        '.claude/**'    ignored seen    ignored
neighbours .gitignore        "$(sed -n '/^# >>>/,/^# <<</p' "$G"; echo '.claude/.idd/')" ignored seen ignored   # behind the block of Test 1
# below the top of the repository the branch writes the .gitignore of that folder, and the one at the top stays
R="$(mk)" || exit 1; printf '.claude/\n' > "$R/.gitignore"; mkdir -p "$R/pkg/a"
apply_stage45_carveout "$R/pkg/a/.gitignore"; RC=$?
assert_eq "in pkg/a: the run log there is seen; the .gitignore at the top is as it was, the one of pkg/a holds the block" "seen 0 .claude/ 1" \
  "$(seen pkg/a/.claude/.idd/issue-runs/x.jsonl) $RC $(cat "$R/.gitignore") $(grep -cF "$NEW_SENTINEL" "$R/pkg/a/.gitignore")"

# --- Test 2: MIGRATION — pre-#192 OLD-format block stripped, no duplicate ------
# spectra-scenario: git-ignore-block-writer-helper / A block from before the helper / the older block is replaced once
R="$(mk)" || exit 1; G="$R/.gitignore"
{
  printf '# user top\n*.log\n.claude/\n'
  printf '%s\n' "$OLD_MARKER"
  printf '# rationale comment a\n# rationale comment b\n'
  printf '!.claude\n.claude/*\n!.claude/.idd\n.claude/.idd/*\n!.claude/.idd/issue-runs\n'
  printf '\n# user section AFTER block\nbuild/\n'
} > "$G"
apply_stage45_carveout "$G"
refute "migration: OLD marker gone"               grep -qxF "$OLD_MARKER" "$G"
assert_eq "migration: NEW sentinel appears once" "1" "$(grep -cF "$NEW_SENTINEL" "$G")"
refute "migration: run-log trackable"             git -C "$R" check-ignore -q .claude/.idd/issue-runs/x.jsonl
assert_grep "migration: user top preserved"       "# user top" "$(cat "$G")"
assert_grep "migration: user AFTER section preserved" "# user section AFTER block" "$(cat "$G")"
require "migration: user *.log still effective"   git -C "$R" check-ignore -q debug.log
require "migration: user build/ still effective"  git -C "$R" check-ignore -q build/x
BEFORE="$(cksum < "$G")"; apply_stage45_carveout "$G"
assert_eq "migration: a second run changes nothing" "$BEFORE" "$(cksum < "$G")"

# --- Test 3: idempotent — run the refactored flow twice → one block -----------
R="$(mk)" || exit 1; G="$R/.gitignore"
printf '.claude/\n' > "$G"
apply_stage45_carveout "$G"
apply_stage45_carveout "$G"
assert_eq "idempotent: NEW sentinel once after 2 runs" "1" "$(grep -cF "$NEW_SENTINEL" "$G")"
refute "idempotent: still trackable"              git -C "$R" check-ignore -q .claude/.idd/issue-runs/x.jsonl

# --- Test 4: MIGRATION of pre-#192 4-LINE old block (missing leading !.claude) -
# The historical #55 code had explicit upgrade logic for a 4-line block (marker
# present but `!.claude` absent). Confirm migration handles it: strip cleanly,
# no orphan pattern line, no duplicate.
R="$(mk)" || exit 1; G="$R/.gitignore"
{
  printf '# user top\n.claude/\n'
  printf '%s\n' "$OLD_MARKER"
  printf '# rationale\n'
  printf '.claude/*\n!.claude/.idd\n.claude/.idd/*\n!.claude/.idd/issue-runs\n'
  printf '\n# user tail\nnode_modules/\n'
} > "$G"
apply_stage45_carveout "$G"
refute "4-line: OLD marker gone"                  grep -qxF "$OLD_MARKER" "$G"
assert_eq "4-line: NEW sentinel once"            "1" "$(grep -cF "$NEW_SENTINEL" "$G")"
# no ORPHAN old pattern line left outside the new sentinel block:
ORPHANS=$(awk -v b="$NEW_SENTINEL" '$0==b{f=1} f{next} /^(!?\.claude(\/(\*|\.idd(\/(\*|issue-runs))?))?)$/{print}' "$G" | wc -l | tr -d ' ')
assert_eq "4-line: no orphan carve-out pattern outside new block" "0" "$ORPHANS"
refute "4-line: run-log trackable"                git -C "$R" check-ignore -q .claude/.idd/issue-runs/x.jsonl
assert_grep "4-line: user top preserved"          "# user top" "$(cat "$G")"
assert_grep "4-line: user tail preserved"         "# user tail" "$(cat "$G")"
require "4-line: node_modules/ still effective"   git -C "$R" check-ignore -q node_modules/x

# --- Test 5: helper FAILURE (corrupted block) → sed skipped, .gitignore not half-edited
# A .gitignore with a BEGIN sentinel but no END makes the helper abort (exit 2).
# The skill then falls back to skip-commit; crucially the bare-`.claude/` sed must
# NOT have run (it's gated behind helper success), so the file is not half-edited.
R="$(mk)" || exit 1; G="$R/.gitignore"
printf '# top\n.claude/\n%s\n!.claude\n.claude/*\n' "$NEW_SENTINEL" > "$G"   # BEGIN, no END
apply_stage45_carveout "$G"; RC=$?
assert_exit "helper-fail: apply returns non-zero (skill → skip-commit)" 1 "$RC"
require "helper-fail: bare .claude/ NOT removed (sed skipped, not half-edited)" grep -qxF ".claude/" "$G"
assert_grep "helper-fail: user top line preserved" "# top" "$(cat "$G")"

# --- Test 6: a .gitignore that is a symlink to a hook → helper refuses (#447) --
# spec-example: git-ignore-block-writer-helper / the Stage 4.5 carve-out call on a .gitignore linked to a hook
# The branch refuses the link before it writes anything (#825) and falls back to
# skip-commit; the hook's content is unchanged.
R="$(mk)" || exit 1
printf '#!/bin/sh\nexit 0\n' > "$R/.git/hooks/pre-commit"
HOOK_BEFORE="$(cksum < "$R/.git/hooks/pre-commit")"
ln -s .git/hooks/pre-commit "$R/.gitignore"
apply_stage45_carveout "$R/.gitignore" 2>/dev/null; RC=$?
assert_exit "symlink: apply returns non-zero (skill → skip-commit)" 1 "$RC"
assert_eq "symlink: the hook behind .gitignore is unchanged" "$HOOK_BEFORE" "$(cksum < "$R/.git/hooks/pre-commit")"

# --- Test 7: what the branch itself writes does not follow a symlink (#825) ----
# spec-example: git-ignore-block-writer-helper / the writes of the Stage 4.5 branch itself
SHELLS="bash"; command -v zsh >/dev/null 2>&1 && SHELLS="bash zsh"
mode_of() { ls -l "$1" | cut -c1-10; }
for RUN_SHELL in $SHELLS; do
  R="$(mk)" || exit 1
  ln -s .git/hooks/post-checkout "$R/.gitignore"
  apply_stage45_carveout "$R/.gitignore" 2>"$W45/err"; RC=$?
  assert_exit "$RUN_SHELL: a dangling .gitignore symlink → skip-commit" 1 "$RC"
  refute "$RUN_SHELL: ...and what it names is not created" test -e "$R/.git/hooks/post-checkout"
  require "$RUN_SHELL: ...and the link is still there" test -L "$R/.gitignore"
  assert_output_grep "$RUN_SHELL: ...and the message says why" ".gitignore is a symlink" "$W45/err"

  for shape in bare old; do   # the sed after the helper, and the migration before it
    R="$(mk)" || exit 1
    printf '#!/bin/sh\nexit 0\n' > "$R/.git/hooks/pre-commit"; HOOK_BEFORE="$(cksum < "$R/.git/hooks/pre-commit")"
    ln -s .git/hooks/pre-commit "$R/.gitignore.tmp"
    { printf '# top\n.claude/\n'; [ "$shape" = bare ] || printf '%s\n# why\n!.claude\n.claude/*\n!.claude/.idd\n.claude/.idd/*\n!.claude/.idd/issue-runs\n' "$OLD_MARKER"; } > "$R/.gitignore"
    MODE_BEFORE="$(mode_of "$R/.gitignore")"
    apply_stage45_carveout "$R/.gitignore"; RC=$?
    assert_exit "$RUN_SHELL, $shape: a .gitignore.tmp linked to a hook does not stop the carve-out" 0 "$RC"
    assert_eq "$RUN_SHELL, $shape: ...the hook is unchanged" "$HOOK_BEFORE" "$(cksum < "$R/.git/hooks/pre-commit")"
    refute "$RUN_SHELL, $shape: ...the .gitignore is a regular file" test -L "$R/.gitignore"
    assert_eq "$RUN_SHELL, $shape: ...with the mode it had" "$MODE_BEFORE" "$(mode_of "$R/.gitignore")"
    refute "$RUN_SHELL, $shape: ...and the run log is trackable" git -C "$R" check-ignore -q .claude/.idd/issue-runs/x.jsonl
  done
done

# --- Test 8: a rewrite that fails leaves the whole old file, and the branch falls back (#825) ---
# spec-example: git-ignore-block-writer-helper / a rewrite of .gitignore that fails
# The stubs print half an answer and fail, as a full disk would. git-ignore-block.sh uses awk and sed too, so they
# fail only for the two commands of the branch.
mkdir -p "$W45/bin"
for tool in awk sed; do
  real="$(command -v "$tool")"
  case "$tool" in awk) own='marker=# IDD multi' ;; sed) own='claude' ;; esac
  printf '%s\n' '#!/usr/bin/env bash' "case \"\$FAIL_TOOL|\$*\" in \"$tool|\"*\"$own\"*) echo half; exit 1 ;; esac" "exec $real \"\$@\"" > "$W45/bin/$tool"
done
chmod +x "$W45/bin/awk" "$W45/bin/sed"
for RUN_SHELL in $SHELLS; do
  for tool in awk sed; do
    R="$(mk)" || exit 1
    printf '# top\n.claude/\n%s\n# why\n!.claude\n.claude/*\n!.claude/.idd\n.claude/.idd/*\n!.claude/.idd/issue-runs\n# tail\n' "$OLD_MARKER" > "$R/.gitignore"
    cp "$R/.gitignore" "$W45/before"
    ( export FAIL_TOOL="$tool" PATH="$W45/bin:$PATH"; apply_stage45_carveout "$R/.gitignore" 2>"$W45/err" ); RC=$?
    assert_exit "$RUN_SHELL: the $tool rewrite fails → skip-commit" 1 "$RC"
    refute "$RUN_SHELL, $tool: ...no half-written text" grep -qx half "$R/.gitignore"
    assert_grep "$RUN_SHELL, $tool: ...the last line of the file is still there" "# tail" "$(cat "$R/.gitignore")"
    [ "$tool" = sed ] || assert_eq "$RUN_SHELL, $tool: ...nothing was written" "" "$(diff "$W45/before" "$R/.gitignore")"
    assert_eq "$RUN_SHELL, $tool: ...no scratch file is left" ".gitignore" "$(ls -A "$R" | grep gitignore)"
    assert_output_grep "$RUN_SHELL, $tool: ...and it says so" "skip-commit" "$W45/err"
  done
done

print_summary "stage45-carveout-migration"
