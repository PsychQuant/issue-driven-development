#!/usr/bin/env bash
# test.sh — idd-plan takes --cwd, and idd-all hands it over on both rows that
# call idd-plan (PsychQuant/issue-driven-development#389)
#
# idd-all's Phase 2 says every sub-skill must get `--cwd "$CWD"`, or it runs in
# the session's directory. Two rows called `/idd-plan` without it: Phase 3p
# (Plan tier, attended) and Phase 3m (meeting, attended). idd-plan had no
# `--cwd` at all, so `/idd-all #N --cwd <other clone>` ran the gate and posted a
# Plan (or Meeting Plan) on issue #N of the session's repository.
#
# These are instructions a model follows, so the suite reads the texts: each
# place that has to carry the flag is checked where it stands.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
PLAN="$PLUGIN/skills/idd-plan/SKILL.md"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
REF="$PLUGIN/references/cross-repo-cwd.md"
DOCS="$(cd "$PLUGIN/../.." && pwd)/docs/commands.md"

. "$HERE/../../lib/assert-helpers.sh"

# section <file> <heading-regex> → that section, up to the next heading of the same or a higher level
section() {
  LC_ALL=C awk -v start="$2" '
    /^[ \t]*(```|~~~)/ { fence = !fence }
    !fence && /^#+ / { n = length($1); if (on && n <= lvl) exit; if (!on && $0 ~ start) { on = 1; lvl = n } }
    on { print }' "$1"
}

# ── idd-plan ────────────────────────────────────────────────────────────────
HINT=$(awk '/^---$/ { n++; next } n == 1 && /^argument-hint:/ { print }' "$PLAN")
assert_grep "idd-plan: argument-hint names --cwd" '[--cwd /path/to/clone]' "$HINT"

XR=$(section "$PLAN" '^## Cross-repo invocation')
assert_true "idd-plan: has a Cross-repo invocation section" '[ -n "$XR" ]'
assert_grep "idd-plan: the section takes --cwd"                         '`--cwd /path/to/local/clone`' "$XR"
assert_grep "idd-plan: it points at the shared resolution algorithm"    'references/cross-repo-cwd.md' "$XR"
assert_grep "idd-plan: it binds \$CWD and \$GITHUB_REPO"                '`$CWD` 與 `$GITHUB_REPO`' "$XR"
assert_grep "idd-plan: resolution comes before Step 1's first gh call"  '在 Step 1 的第一個 `gh` 呼叫之前' "$XR"
assert_grep "idd-plan: git goes through -C \"\$CWD\""                   'git -C "$CWD" X' "$XR"
assert_grep "idd-plan: gh goes through -R \"\$GITHUB_REPO\""            '-R "$GITHUB_REPO"' "$XR"

# the section stands before the first step that talks to GitHub
XR_LINE=$(grep -n '^## Cross-repo invocation' "$PLAN" | head -1 | cut -d: -f1)
S1_LINE=$(grep -n '^### Step 1:' "$PLAN" | head -1 | cut -d: -f1)
assert_true "idd-plan: the section is above Step 1" '[ -n "$XR_LINE" ] && [ -n "$S1_LINE" ] && [ "$XR_LINE" -lt "$S1_LINE" ]'

S6=$(section "$PLAN" '^### Step 6: Chain to /idd-implement')
assert_true "idd-plan: Step 6 found" '[ -n "$S6" ]'
assert_grep "idd-plan: Step 6 forwards --cwd to idd-implement" 'args="#NNN --cwd $CWD"' "$S6"

# ── idd-all: both rows that dispatch to idd-plan ────────────────────────────
ROW_M=$(grep -F '| `TYPE=meeting` · `VEXIT=0` |' "$ALL")
ROW_P=$(grep -F '| `0` · `Plan` |' "$ALL")
assert_eq   "idd-all: one meeting dispatch row" 1 "$(printf '%s\n' "$ROW_M" | grep -c .)"
assert_eq   "idd-all: one Plan dispatch row"    1 "$(printf '%s\n' "$ROW_P" | grep -c .)"
assert_grep "idd-all: a run does not write a Meeting Plan, and says what does (#918)" '`/idd-plan #$N`,#918' "$ROW_M"
assert_grep "idd-all: Phase 3p calls idd-plan with --cwd" 'Phase 3p: `/idd-plan`**（args 帶 `#$N --cwd $CWD`' "$ROW_P"
assert_output_grep "idd-all: the Skill call for idd-plan carries --cwd" \
  'Skill(skill="issue-driven-dev:idd-plan", args="#$N --cwd $CWD")' "$ALL"
# no dispatch to idd-plan is written as a Skill call without the flag
BARE=$(grep -F 'Skill(skill="issue-driven-dev:idd-plan"' "$ALL" | grep -vF -- '--cwd $CWD' || true)
assert_eq "idd-all: no Skill call for idd-plan without --cwd" "" "$BARE"

# ── the convention and the command reference agree ──────────────────────────
APPLIES=$(grep -F '**Applies to**' "$REF")
assert_grep "cross-repo-cwd.md: idd-plan is in the list of skills that take --cwd" '`idd-plan`' "$APPLIES"
assert_output_grep "cross-repo-cwd.md: shows the idd-plan call" '/idd-plan #43 --cwd /path/to/clone' "$REF"
assert_output_grep "docs/commands.md: the idd-plan syntax line names --cwd (it did before the skill did)" \
  '/idd-plan #N [--pr | --no-pr] [--cwd ...]' "$DOCS"

print_summary "idd-plan-cwd"
