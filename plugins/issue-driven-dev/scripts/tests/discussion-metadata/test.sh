#!/usr/bin/env bash
# test.sh — drift-guard for the discussion-type metadata helper in idd-issue
# (PsychQuant/issue-driven-development#141 feature + #142 bug-prevention safeguards).
#
# SCOPE (artifact-level, like session-start-commit-rule/test.sh): this fixture
# asserts the SHIPPED SKILL.md PROSE that describes Step 3.5. It does NOT execute
# the AskUserQuestion helper (that is a Claude-runtime tool contract, unrunnable
# in a shell harness). What it locks is that the helper's contract — the
# `--discussion` trigger, the four advisory sub-steps, #142's 3 non-negotiable
# label safeguards, and the disclosed native-relationship deferral — cannot be
# silently deleted or reworded out of existence without turning this suite RED.
#
# LEAN-V1 (per feedback_lead_minimal): detection collapses to the `--discussion`
# flag + a config opt-in for the body heuristic (design Q1's own recommended
# default); the native-relationship GraphQL picker is DEFERRED (highest risk,
# reuses a not-yet-generalized code path) and disclosed as such. The fixture
# asserts the deferral is DOCUMENTED, not that the picker exists — a deferred
# item that vanishes from the prose is drift too.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL="$HERE/../../../skills/idd-issue/SKILL.md"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"

echo "discussion-metadata helper drift-guard (#141 + #142)"

assert_file_exists "idd-issue SKILL.md exists" "$SKILL"

# ── #141: detection contract ────────────────────────────────────────────────
# --discussion is the PRIMARY (lean-v1 only) trigger; the body heuristic is
# opt-in behind a config key so a standard bug/feature issue never gets the
# 4-prompt ceremony (design Q1).
assert_output_grep "141 detection: --discussion flag documented"          "--discussion"                    "$SKILL"
assert_output_grep "141 detection: body heuristic is config opt-in"        "discussion_metadata_heuristic"   "$SKILL"

# ── #141: the helper section itself ─────────────────────────────────────────
assert_output_grep "141 helper: Step 3.5 section header present"           "Step 3.5: Discussion Metadata Helper" "$SKILL"
assert_output_grep "141 helper: bootstrap stage task named"                "discussion_metadata_helper"      "$SKILL"

# ── #141: advisory sub-steps (surface-only, never auto-set) ──────────────────
# (a) assignee reused from the tagging-collaborators-verified @login set.
assert_output_grep "141 (a) assignee: --add-assignee path documented"      "--add-assignee"                  "$SKILL"
# (b) label default is config-overridable (design Q2/Q3 + #142 Q3).
assert_output_grep "141 (b) label: config-overridable discussion_label"    "discussion_label"                "$SKILL"
# (c) milestone only on a time-bound signal — reuses Step 4.5 machinery.
assert_output_grep "141 (c) milestone: time-bound gate documented"         "time-bound"                      "$SKILL"
# (d) native relationship DEFERRED (lean cut) — deferral must be DISCLOSED.
assert_output_grep "141 (d) native relationship deferral disclosed"        "Native relationship suggestion (deferred" "$SKILL"

# ── #142: three non-negotiable label safeguards baked into Step 3.5 ──────────
# S1: never trust `gh label create`'s silent success — verify by reading back.
assert_output_grep "142 S1: verify-by-read after label create"             "VERIFY by reading back"          "$SKILL"
# S2: pre-add existence check for the --add-label path.
assert_output_grep "142 S2: pre-add label existence check"                 "Pre-add existence check"         "$SKILL"
# S2 control-flow (verify round-1 regression guard, #248): the --add-label MUST be
# GATED on label_exists — an unconditional blind add silently auto-creates a white
# label, the exact edge #142 S2 exists to prevent. Prose-drift can't be caught for
# free (bash isn't shell-run here), so lock the distinctive gated-branch phrase.
assert_output_grep "142 S2: --add-label gated on existence (no blind add)"  "不 blind add"                    "$SKILL"
# S3: UI cache-sync hint — the exact confusing string + the remedy.
assert_output_grep "142 S3: cache-lag hint names the 'Invalid value' string" "Invalid value"                 "$SKILL"
assert_output_grep "142 S3: cache-lag hint gives hard-refresh remedy"       "hard refresh"                    "$SKILL"

# ── #440: Step 3.5 names the repo as owner/repo and edits through the gate ───
# Step 2.6 sets REPO to the repo name WITHOUT the owner, and only when the body
# has mentions. (a) and (c) used it as `--repo "$REPO"` / `repos/$REPO/…`: gh
# refuses the bare name, the REST path 404s, and with REPO unset `--repo ""`
# falls back to the cwd repository. They must use $GITHUB_REPO, and the (a)
# edit must go through gh-egress.sh like Step 4.5's milestone edit does.
# The label sub-step (b) is switched by #411 and is not asserted here.
STEP35="$(mktemp)"; SUB_A="$(mktemp)"; SUB_C="$(mktemp)"
trap 'rm -f "$STEP35" "$SUB_A" "$SUB_C"' EXIT
awk '/^### Step 3\.5: /{on=1} on && /^### Step 3\.6: /{exit} on' "$SKILL" > "$STEP35"
awk '/^#### \(a\) /{on=1; print; next} on && /^#### /{exit} on' "$STEP35" > "$SUB_A"
awk '/^#### \(c\) /{on=1; print; next} on && /^#### /{exit} on' "$STEP35" > "$SUB_C"
require "440 fixture: Step 3.5 section extracted" test -s "$STEP35"
require "440 fixture: sub-step (a) extracted" test -s "$SUB_A"
require "440 fixture: sub-step (c) extracted" test -s "$SUB_C"
# (a) assignee
refute_output_grep "440 (a): no bare \$REPO as --repo"                 '--repo "$REPO"'                   "$SUB_A"
refute_output_grep "440 (a): no repos/\$REPO/ REST path"               'repos/$REPO/'                     "$SUB_A"
assert_output_grep "440 (a): the assign edit names \$GITHUB_REPO"      '--repo "$GITHUB_REPO" --add-assignee' "$SUB_A"
assert_output_grep "440 (a): collaborators listed from \$GITHUB_REPO"  'repos/$GITHUB_REPO/collaborators' "$SUB_A"
assert_output_grep "440 (a): the assign edit goes through gh-egress"   'scripts/gh-egress.sh" edit "$NUMBER"' "$SUB_A"
refute_output_grep "440 (a): no raw gh issue edit for the assignee"    'gh issue edit "$NUMBER"'          "$SUB_A"
ASSIGN_LINE="$(grep -F -- '--add-assignee' "$SUB_A")"
assert_eq "440 (a): exactly one line carries --add-assignee" 1 "$(printf '%s\n' "$ASSIGN_LINE" | grep -c .)"
assert_grep "440 (a): the assign edit carries the scrub attestation" '--scrub-attested "$SCRUB_LEVEL"' "$ASSIGN_LINE"
assert_grep "440 (a): …and the mention attestation pass-through"     '${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}' "$ASSIGN_LINE"
# (c) milestone
refute_output_grep "440 (c): no repos/\$REPO/ REST path"               'repos/$REPO/'                     "$SUB_C"
assert_output_grep "440 (c): milestones read from \$GITHUB_REPO"       'repos/$GITHUB_REPO/milestones'    "$SUB_C"
assert_output_grep "440 (c): the milestone edit goes through gh-egress" 'gh-egress.sh edit "$NUMBER" --repo "$GITHUB_REPO" --milestone' "$SUB_C"
# the section says why, so the next edit does not bring $REPO back
assert_output_grep "440: Step 3.5 states the \$GITHUB_REPO rule"       '一律用 `$GITHUB_REPO`'             "$STEP35"
# Outside (b), nothing in Step 3.5 uses the bare name.
REST35="$(awk '/^#### \(b\) /{skip=1; next} skip && /^#### /{skip=0} !skip' "$STEP35" | grep -F -- '$REPO' | grep -vF -- '$GITHUB_REPO' | grep -vF -- '不用 `$REPO`' | grep -vF -- '的 `$REPO` ' || true)"
assert_eq "440: no other \$REPO use in Step 3.5 outside (b)" "" "$REST35"
# The premise, checked rather than assumed: Step 2.6 really does cut the owner off.
assert_output_grep "440 premise: Step 2.6 sets REPO to the name without the owner" 'REPO=$(printf '\''%s\n'\'' "$GITHUB_REPO" | cut -d/ -f2)' "$SKILL"

print_summary "discussion-metadata (#141 + #142)"
