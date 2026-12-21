#!/usr/bin/env bash
# Test: a multi-finding run log that holds a third party's own words is not committed (#421).
#
# The run log of /idd-issue multi-finding mode keeps each finding's quote verbatim, and it was committed by default.
# When the source is a chat, a transcript or a letter, the quote is someone else's words, and a commit puts them on the
# remote (the rule "third-party verbatim content does not go to remote" holds even for a private repository). The
# maintainer's decision: when any finding is marked third-party in the Stage 3 preview, the whole run log stays on this
# machine. The `third-party-run-log` block of Stage 4.5 is RUN out of SKILL.md in a throwaway repository.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-issue/SKILL.md"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup

BLOCK="$(awk '/# >>> third-party-run-log/{f=1; next} /# <<< third-party-run-log/{f=0} f' "$SKILL")"
assert_true "Stage 4.5 has a third-party-run-log block" '[ -n "$BLOCK" ]'

new_repo() {
  local d; d="$(git_fixture_mktemp)" || exit 1
  git_fixture_init "$d" -b main
  git -C "$d" config user.email t@t.t
  git -C "$d" config user.name t
  mkdir -p "$d/.claude/.idd/issue-runs"
  printf '%s' "$d"
}
# run the block in repository $1 with THIRD_PARTY_FINDINGS=$2 ('-' = unset) and run id $3; prints the decision
run_block() {
  local repo="$1" n="$2" id="$3" decision
  if [ "$n" = - ]; then
    decision="$(cd "$repo" && env -u THIRD_PARTY_FINDINGS JSONL_PATH=".claude/.idd/issue-runs/$id.jsonl" RUN_ID="$id" \
      JSONL_GITIGNORE_DECISION="${PRESET:-}" CLAUDE_PLUGIN_ROOT="$PLUGIN" bash -c "$BLOCK"$'\n''printf "%s" "${JSONL_GITIGNORE_DECISION:-}"' 2>"$repo/err")"
  else
    decision="$(cd "$repo" && env THIRD_PARTY_FINDINGS="$n" JSONL_PATH=".claude/.idd/issue-runs/$id.jsonl" RUN_ID="$id" \
      JSONL_GITIGNORE_DECISION="${PRESET:-}" CLAUDE_PLUGIN_ROOT="$PLUGIN" bash -c "$BLOCK"$'\n''printf "%s" "${JSONL_GITIGNORE_DECISION:-}"' 2>"$repo/err")"
  fi
  printf '{}\n' > "$repo/.claude/.idd/issue-runs/$id.jsonl"
  printf '%s' "$decision"
}
untracked() { git -C "$1" status --porcelain --untracked-files=all -- .claude/.idd/issue-runs | sed 's/^?? //'; }

# spec-example: idd-issue-multi-finding-source / the commit decision by count
R="$(new_repo)" || exit 1
D="$(run_block "$R" 0 2026-12-21T01:00:00.000Z)"
assert_eq "no third-party finding: the block leaves the decision to the gate below" "" "$D"
assert_grep "… and the run log can be committed (untracked, not ignored)" "2026-12-21T01:00:00.000Z.jsonl" "$(untracked "$R")"

D="$(run_block "$R" 2 2026-12-21T02:00:00.000Z)"
assert_eq "two third-party findings: third-party-local" "third-party-local" "$D"
refute_grep "… the run log is not offered to git" "2026-12-21T02:00:00.000Z.jsonl" "$(untracked "$R")"
assert_true "… git ignores it (through .git/info/exclude)" 'git -C "$R" check-ignore -q .claude/.idd/issue-runs/2026-12-21T02:00:00.000Z.jsonl'
assert_grep "… the exclude file names this run" "2026-12-21T02:00:00.000Z.jsonl" "$(cat "$R/.git/info/exclude")"
assert_grep "… and it says why, once" "third party" "$(cat "$R/err")"
refute_grep "… .gitignore is not touched" "issue-runs" "$(cat "$R/.gitignore" 2>/dev/null)"

D="$(run_block "$R" 1 2026-12-21T03:00:00.000Z)"
assert_true "a second run is excluded too" 'git -C "$R" check-ignore -q .claude/.idd/issue-runs/2026-12-21T03:00:00.000Z.jsonl'
assert_true "… and the first one still is" 'git -C "$R" check-ignore -q .claude/.idd/issue-runs/2026-12-21T02:00:00.000Z.jsonl'
assert_grep "… while a run without third-party words stays committable" "2026-12-21T01:00:00.000Z.jsonl" "$(untracked "$R")"

D="$(run_block "$R" - 2026-12-21T04:00:00.000Z)"
assert_eq "the count left unset counts as third-party" "third-party-local" "$D"
assert_grep "… and the line says the count was not given (not that a finding quotes a third party)" "was not given" "$(cat "$R/err")"
assert_grep "the skill block says to set the count in the same call" "THIRD_PARTY_FINDINGS=<" "$BLOCK"
assert_true "… and that run log is ignored" 'git -C "$R" check-ignore -q .claude/.idd/issue-runs/2026-12-21T04:00:00.000Z.jsonl'
D="$(run_block "$R" "two" 2026-12-21T05:00:00.000Z)"
assert_eq "a count that is not a number counts as third-party" "third-party-local" "$D"

PRESET=bypass-env-var D="$(PRESET=bypass-env-var run_block "$R" 3 2026-12-21T06:00:00.000Z)"
assert_eq "IDD_JSONL_GITIGNORE_GATE=false does not commit third-party words" "third-party-local" "$D"
D="$(PRESET=skip-commit run_block "$R" 3 2026-12-21T07:00:00.000Z)"
assert_eq "an unattended skip-commit becomes third-party-local (the file is excluded too)" "third-party-local" "$D"
assert_true "… and that run log is ignored" 'git -C "$R" check-ignore -q .claude/.idd/issue-runs/2026-12-21T07:00:00.000Z.jsonl'

# a linked worktree: git reads info/exclude from the common git dir, not from .git/worktrees/<name>
WM="$(new_repo)" || exit 1
git -C "$WM" commit -q --allow-empty -m base
WT="$(git_fixture_mktemp)" || exit 1
git -C "$WM" worktree add -q "$WT" -b side
mkdir -p "$WT/.claude/.idd/issue-runs"
D="$(run_block "$WT" 1 2026-12-21T09:00:00.000Z)"
assert_eq "linked worktree: third-party-local" "third-party-local" "$D"
assert_true "… git in the worktree ignores the run log" 'git -C "$WT" check-ignore -q --no-index .claude/.idd/issue-runs/2026-12-21T09:00:00.000Z.jsonl'
git -C "$WT" add -A >/dev/null 2>&1
refute_grep "… and git add -A does not stage it" "2026-12-21T09:00:00.000Z.jsonl" "$(git -C "$WT" diff --cached --name-only)"

# a .gitignore rule that re-includes the run log files wins over info/exclude: the block stops (the #55 carve-out
# re-includes the directory only, so the file pattern of info/exclude still applies to it — checked below)
RI="$(new_repo)" || exit 1
printf '%s\n' '!*.jsonl' > "$RI/.gitignore"
( cd "$RI" && env THIRD_PARTY_FINDINGS=1 JSONL_PATH=".claude/.idd/issue-runs/2026-12-21T10:00:00.000Z.jsonl" RUN_ID=x \
    CLAUDE_PLUGIN_ROOT="$PLUGIN" bash -c "$BLOCK"$'\n''printf "reached\n"' ) > "$RI/out" 2>"$RI/err"; RC=$?
assert_true "a run log git would still take: the block stops (non-zero)" '[ "$RC" -ne 0 ]'
refute_grep "… nothing after it runs" "reached" "$(cat "$RI/out")"
assert_grep "… and it says why" "still not ignored" "$(cat "$RI/err")"
CO="$(new_repo)" || exit 1
printf '%s\n' '!.claude' '.claude/*' '!.claude/.idd' '.claude/.idd/*' '!.claude/.idd/issue-runs' > "$CO/.gitignore"
D="$(run_block "$CO" 1 2026-12-21T11:00:00.000Z)"
assert_true "with the #55 carve-out in .gitignore the run log is still ignored" 'git -C "$CO" check-ignore -q --no-index .claude/.idd/issue-runs/2026-12-21T11:00:00.000Z.jsonl'
assert_eq "… and the decision is third-party-local, not a stop" "third-party-local" "$D"

# outside a git work tree there is nothing to commit: the decision is still recorded, and nothing fails
NG="$(git_fixture_mktemp)" || exit 1
mkdir -p "$NG/.claude/.idd/issue-runs"
D="$(run_block "$NG" 1 2026-12-21T08:00:00.000Z)"
assert_eq "outside a git work tree: third-party-local, no error" "third-party-local" "$D"

# the rest of Stage 4.5 knows the value: the gate below runs only when no decision was made, and the case has an arm for it
assert_grep "the materialize case has an arm for third-party-local" '"third-party-local")' "$(cat "$SKILL")"
# spectra-scenario: idd-issue-multi-finding-source / A row that quotes a third party is marked
assert_grep "the Stage 3 preview shows who said each finding" "[third party]" "$(awk '/^#### Stage 3: Batch preview/{f=1} /^#### Stage 4:/{f=0} f' "$SKILL")"
assert_grep "… and names the count Stage 4.5 reads" "THIRD_PARTY_FINDINGS" "$(awk '/^#### Stage 3: Batch preview/{f=1} /^#### Stage 4:/{f=0} f' "$SKILL")"
assert_grep "the skill points at the general repository-content gate (#395)" "#395" "$(awk '/# >>> third-party-run-log/{f=1} /# <<< third-party-run-log/{f=0} f' "$SKILL")"

print_summary "multi-finding-third-party"
