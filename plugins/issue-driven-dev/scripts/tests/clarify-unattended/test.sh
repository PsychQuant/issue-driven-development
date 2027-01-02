#!/usr/bin/env bash
# clarify-unattended suite (#428) — idd-clarify Step 4.8.A decides unattended mode as references/unattended-contract.md
# says: the environment variable first, then the state file of an unattended run. Standard input that is not a terminal
# does not make a run unattended: the Bash tool of the harness never has one (#222), so the TTY test the spec once
# required would make every run unattended.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
export IDD_RUNS_DIR="$W/runs" CLAUDE_CODE_SESSION_ID=clarify-test
SKILL="$PLUGIN/skills/idd-clarify/SKILL.md"

# The block of Step 4.8.A, as the skill writes it.
awk '/^### Step 4\.8\.A/{f=1} f&&/^```bash/{b=1; next} b&&/^```/{exit} b' "$SKILL" > "$W/step.sh"
require "Step 4.8.A's block was found in the skill" grep -q 'is_unattended' "$W/step.sh"
refute_output_grep "… and it does not test for a terminal" '-t 0' "$W/step.sh"

R="$W/repo"; git_fixture_init "$R"; git -C "$R" commit -q --allow-empty -m x
decide() { # env-flag(yes|no) [directive, default yes] → IS_UNATTENDED as the block sets it, run in R with standard input not a terminal
  ( cd "$R" || exit 1
    if [ "$1" = yes ]; then export IDD_ALL_UNATTENDED=1; else unset IDD_ALL_UNATTENDED; fi
    CLAUDE_PLUGIN_ROOT="$PLUGIN" bash -c '. "$1"; printf %s "$IS_UNATTENDED"' _ <(sed "s/'<yes|no>'/'${2:-yes}'/" "$W/step.sh") < /dev/null )
}

echo "clarify-unattended: Step 4.8.A"
# spec-example: idd-clarify / how Step 4.8.A decides
assert_eq "IDD_ALL_UNATTENDED=1, no state file: unattended" "true" "$(decide yes)"
assert_eq "neither, standard input not a terminal: attended" "false" "$(decide no)"
( . "$PLUGIN/scripts/lib/unattended-state.sh"; mark_unattended "$R" idd-all ) 2> /dev/null
assert_eq "the state file of an unattended run, no variable: unattended" "true" "$(decide no)"
python3 -I "$PLUGIN/scripts/run-questions.py" begin --repo o/r > /dev/null
assert_eq "a run with a question list: the rows start as surfaced, and Step 6.5 asks them (#918)" "false" "$(decide no)"
python3 -I "$PLUGIN/scripts/run-questions.py" end > /dev/null
assert_eq "that run ended: unattended again" "true" "$(decide no)"
( . "$PLUGIN/scripts/lib/unattended-state.sh"; clear_unattended "$R" )
assert_eq "the state file cleared again: attended" "false" "$(decide no)"
( . "$PLUGIN/scripts/lib/unattended-state.sh"; mark_unattended "$R" idd-all ) 2> /dev/null; python3 -I "$PLUGIN/scripts/run-questions.py" begin --repo o/r > /dev/null
OUT="$(decide no no 2> "$W/err")"; assert_eq "a list is open and the directive is missing: the step stops" "3 " "$? $OUT"
python3 -I "$PLUGIN/scripts/run-questions.py" active > /dev/null; assert_exit "… the list of the run stays" 0 $?
( . "$PLUGIN/scripts/lib/unattended-state.sh"; idd_end_leftover "$R" ) > /dev/null
assert_eq "the run was broken off, and what it left is ended: attended" "false" "$(decide no no)"
# the calls of a run that lead here carry the directive
assert_eq "idd-all gives the directive to every idd-issue it calls" 2 "$(grep -c 'args 末尾加一行 `UNATTENDED MODE — called by /idd-all orchestrator. Suppress AskUserQuestion.`.*idd-issue' "$PLUGIN/skills/idd-all/SKILL.md")"
assert_grep "… and idd-issue passes it on" "+ the UNATTENDED MODE line" "$(grep 'idd-clarify", args=' "$PLUGIN/skills/idd-issue/SKILL.md")"

print_summary "clarify-unattended"
