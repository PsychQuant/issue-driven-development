#!/usr/bin/env bash
# test.sh — drift-guard for the #226 gh-egress wider rollout (Phase 2 of #202).
#
# Phase 1 wired only idd-issue; every other skill's comment/edit egress went
# raw `gh issue comment|edit` — no attestation gate, no privacy/mention nets,
# leaving #117's headline scenario (comment @mention) mechanically unenforced.
# This suite locks the Phase-2 wiring: each rolled-out SKILL routes its
# executable comment/edit call sites through scripts/gh-egress.sh with a
# --scrub-attested level, and the exact pre-rollout raw call lines are GONE
# (refuted verbatim, so a revert or a copy-paste regression turns RED).
#
# Whitelist (deliberately NOT wired / not egress):
#   - `gh issue close`            — not a content egress verb (wrapper scope is
#                                   create|comment|edit per #202 D2)
#   - audit-block PATCH surgery (non-idd-edit sites) — tracked separately;
#     idd-edit's Step-6 comment PATCH was RETIRED from this whitelist by #273:
#     it now routes through the wrapper's edit-comment verb (asserted below)
#   - prose/table MENTIONS of `gh issue comment` (rules text, rationale) — only
#     executable call lines were wired
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
SK="$PLUGIN_ROOT/skills"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"

# ── every rolled-out skill routes egress through the wrapper ──
# #273: comment surgery wired — the raw Step-6 PATCH line is refuted verbatim
refute_output_grep "idd-edit: raw Step-6 comment PATCH gone (#273)" 'issues/comments/$COMMENT_ID \' "$SK/idd-edit/SKILL.md"
# #351 round 9: idd-edit's writes moved into its helper (shell state did not
# survive the user's confirmation); the helper dispatches through the wrapper.
EDIT_HELPER="$SK/../scripts/idd-edit-helper.py"
assert_output_grep "idd-edit: the helper writes via the edit-comment verb" '_egress(["edit-comment", num' "$EDIT_HELPER"
assert_output_grep "idd-edit: the helper runs gh-egress.sh" '"gh-egress.sh")' "$EDIT_HELPER"
assert_output_grep "idd-edit: the helper carries a scrub attestation" '"--scrub-attested", tier] + _mention_args(st["mentions"])' "$EDIT_HELPER"
assert_output_grep "idd-edit: the SKILL attests after its privacy review" "--scrub-attested '<SCRUB>'" "$SK/idd-edit/SKILL.md"

for sk in idd-comment idd-diagnose idd-implement idd-verify idd-close idd-update; do
  assert_output_grep "$sk: routes egress via gh-egress.sh" "gh-egress.sh" "$SK/$sk/SKILL.md"
  assert_output_grep "$sk: carries a scrub attestation"    "--scrub-attested" "$SK/$sk/SKILL.md"
done

# ── the exact pre-rollout raw call lines are gone (verbatim refutes) ──
refute_output_grep "idd-comment: raw body-file comment gone" \
  'gh issue comment $NUMBER --repo $GITHUB_REPO --body-file /tmp/idd-comment-$$.md' \
  "$SK/idd-comment/SKILL.md"
refute_output_grep "idd-diagnose: raw diagnosis-report comment gone" \
  'gh issue comment $NUMBER --repo $GITHUB_REPO --body "$DIAGNOSIS_REPORT"' \
  "$SK/idd-diagnose/SKILL.md"
refute_output_grep "idd-implement: raw implementation-plan comment gone" \
  'gh issue comment $NUMBER --repo $GITHUB_REPO --body "$IMPLEMENTATION_PLAN"' \
  "$SK/idd-implement/SKILL.md"
refute_output_grep "idd-verify: raw merged-findings comment gone" \
  'gh issue comment $NUMBER --repo $GITHUB_REPO --body "$MERGED_FINDINGS"' \
  "$SK/idd-verify/SKILL.md"
refute_output_grep "idd-close: raw closing-comment capture gone" \
  'CLOSING_COMMENT_URL=$(gh issue comment $NUMBER --repo $GITHUB_REPO --body "$CLOSING_COMMENT")' \
  "$SK/idd-close/SKILL.md"
refute_output_grep "idd-update: raw body edit gone" \
  'gh issue edit $NUMBER --repo $GITHUB_REPO --body "$UPDATED_BODY"' \
  "$SK/idd-update/SKILL.md"

# ── level resolution is cited, not re-invented per skill ──
for sk in idd-comment idd-diagnose idd-plan idd-implement idd-verify idd-close idd-update; do
  assert_output_grep "$sk: cites privacy-scrubbing rule for \$SCRUB_LEVEL" "privacy-scrubbing" "$SK/$sk/SKILL.md"
done

# ── #483: the follow-up filing procedure (IC_R011) files through the wrapper ──
# references/ic-r011-checkpoint.md is the creation procedure that idd-diagnose, idd-plan, idd-implement, idd-issue
# and idd-verify follow for follow-up issues. Its Section 1.2 command was a raw `gh issue create`, so a follow-up
# filed by the book skipped the attestation gate and the mechanical nets.
IC="$PLUGIN_ROOT/references/ic-r011-checkpoint.md"
# The fenced block under the 1.2 heading, without comment lines.
IC_CMD="$HERE/.ic-r011-cmd.$$"
trap 'rm -f "$IC_CMD"' EXIT
awk '
  /^### 1\.3 / { exit }
  /^### 1\.2 / { insec = 1; next }
  insec && /^```/ { fenced = !fenced; next }
  insec && fenced && $0 !~ /^[[:space:]]*#/ { print }
' "$IC" > "$IC_CMD"
assert_output_grep "ic-r011 §1.2: the filing command is found" "create" "$IC_CMD"
assert_output_grep "ic-r011 §1.2: files via gh-egress.sh create" 'scripts/gh-egress.sh" create' "$IC_CMD"
assert_output_grep "ic-r011 §1.2: carries a scrub attestation" '--scrub-attested "$SCRUB_LEVEL"' "$IC_CMD"
refute_output_grep "ic-r011 §1.2: the raw gh issue create call is gone" "gh issue create" "$IC_CMD"
assert_output_grep "ic-r011 §1.2: keeps the P3 follow-up labels" '--label "$type,confidence:confirmed,priority:P3"' "$IC_CMD"
assert_output_grep "ic-r011 §1.2: cites the privacy-scrubbing rule for \$SCRUB_LEVEL" "rules/privacy-scrubbing.md" "$IC"
refute_output_grep "ic-r011 §1.1: the procedure no longer loops raw gh issue create" 'Loop `gh issue create`' "$IC"
assert_output_grep "ic-r011 §1.1: the procedure loops gh-egress.sh create" 'Loop `gh-egress.sh create`' "$IC"
assert_output_grep "ic-r011 §4.2: a follow-up that was not filed leaves an audit line" "Not filed: {title}" "$IC"
# The wrapper has to accept the verb the procedure now names.
assert_output_grep "gh-egress.sh documents the create verb" "gh-egress.sh <create|" "$PLUGIN_ROOT/scripts/gh-egress.sh"

# ── #427: the four writes #226 never reached ──
# spec-example: gh-egress-call-sites / the four writes that went around the wrapper
for sk in idd-plan idd-clarify idd-all-chain; do
  assert_output_grep "$sk: routes egress via gh-egress.sh (#427)" "gh-egress.sh" "$SK/$sk/SKILL.md"
  assert_output_grep "$sk: carries a scrub attestation (#427)"    "--scrub-attested" "$SK/$sk/SKILL.md"
done
for sk in idd-clarify idd-all-chain; do
  assert_output_grep "$sk: cites privacy-scrubbing rule for \$SCRUB_LEVEL" "privacy-scrubbing" "$SK/$sk/SKILL.md"
done
for sk in idd-plan idd-clarify idd-close idd-all-chain; do
  assert_output_grep "$sk: Step 0 has a privacy_scrub_gate task (#427)" 'TaskCreate(name="privacy_scrub_gate"' "$SK/$sk/SKILL.md"
done
refute_output_grep "idd-plan: raw Implementation Plan comment gone" \
  'gh issue comment $NUMBER --repo $GITHUB_REPO --body "$IMPLEMENTATION_PLAN"' "$SK/idd-plan/SKILL.md"
refute_output_grep "idd-clarify: raw body edit gone" \
  'gh issue edit "$NUMBER" --repo "$GITHUB_REPO" --body "$NEW_BODY"' "$SK/idd-clarify/SKILL.md"
refute_output_grep "idd-clarify: the write is not piped into tail (a refusal would read as success)" \
  '--scrub-attested "$SCRUB_LEVEL" 2>&1 | tail' "$SK/idd-clarify/SKILL.md"
refute_output_grep "idd-close: raw residue follow-up create gone" \
  'NEW_ISSUE_URL=$(gh issue create --repo "$GITHUB_REPO"' "$SK/idd-close/SKILL.md"
assert_output_grep "idd-close: the residue follow-up is filed via gh-egress.sh create" \
  'NEW_ISSUE_URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create --repo "$GITHUB_REPO"' "$SK/idd-close/SKILL.md"
assert_output_grep "idd-close: a residue follow-up that was not filed is not recorded as filed" "Not filed: " "$SK/idd-close/SKILL.md"
refute_output_grep "idd-all-chain: raw root-body edit gone" \
  'gh issue edit "$ROOT_ISSUE" -R "$GITHUB_REPO" --body "$NEW_BODY"' "$SK/idd-all-chain/SKILL.md"
assert_output_grep "idd-all-chain: a body that could not be read is not overwritten" 'audit not written' "$SK/idd-all-chain/SKILL.md"

print_summary "gh-egress-rollout (#226)"
