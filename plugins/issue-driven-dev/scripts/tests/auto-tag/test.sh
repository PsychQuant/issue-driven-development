#!/usr/bin/env bash
# test.sh — drift-guard for selective git auto-tag (#85).
#
# #85 adds selective git-tag automation at two IDD milestones:
#   - idd-issue creates `idd-{N}-baseline` (main HEAD at issue-open = rollback anchor)
#   - idd-verify creates `idd-{N}-verified` on Aggregate PASS (review snapshot)
# opt-out via config `auto_tag.enabled`, idempotent, graceful-skip on push failure.
#
# WHY A CONTENT DRIFT-GUARD: the tag behaviors live in prose SKILL.md files
# (idd-issue Step 0/creation, idd-verify Aggregate-PASS branch) + a config schema
# (config-protocol.md) — AI prompts, not executable code. The falsifiable
# equivalent is asserting each file encodes the tag contract. The schema is
# documented across files that MUST agree; the failure mode is DRIFT (rename a
# format key in the schema, forget the SKILL that references it). Needles below
# are distinctive to #85 (0-occurrence before the change), so each is a genuine
# drift signal.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
PROTOCOL="$PLUGIN_ROOT/references/config-protocol.md"
ISSUE="$PLUGIN_ROOT/skills/idd-issue/SKILL.md"
VERIFY="$PLUGIN_ROOT/skills/idd-verify/SKILL.md"
README="$PLUGIN_ROOT/README.md"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"
. "$PLUGIN_ROOT/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup

assert_file_exists "config-protocol.md exists" "$PROTOCOL"
assert_file_exists "idd-issue SKILL.md exists" "$ISSUE"
assert_file_exists "idd-verify SKILL.md exists" "$VERIFY"
assert_file_exists "plugin README.md exists" "$README"

# ── config-protocol.md: the auto_tag schema (source of truth) ──
assert_output_grep "protocol: declares the auto_tag field section" "### \`auto_tag\` field" "$PROTOCOL"
assert_output_grep "protocol: auto_tag config key"                 "auto_tag"               "$PROTOCOL"
assert_output_grep "protocol: enabled key (default-on / opt-out)"  "enabled"                "$PROTOCOL"
assert_output_grep "protocol: baseline_format key"                 "baseline_format"        "$PROTOCOL"
assert_output_grep "protocol: verified_format key"                 "verified_format"        "$PROTOCOL"
assert_output_grep "protocol: push_remote key"                     "push_remote"            "$PROTOCOL"
assert_output_grep "protocol: baseline tag naming default"         "idd-{N}-baseline"       "$PROTOCOL"
assert_output_grep "protocol: verified tag naming default"         "idd-{N}-verified"       "$PROTOCOL"
# default-ON must be explicit + opt-out documented (user decision 2026-07-09)
assert_output_grep "protocol: default-on documented"               "default"                "$PROTOCOL"
assert_output_grep "protocol: opt-out documented"                  "enabled: false"         "$PROTOCOL"
# tag push is a repo-wide side effect — must be surfaced so default-on isn't a surprise
assert_output_grep "protocol: push side-effect surfaced"           "side effect"            "$PROTOCOL"

# ── idd-issue: baseline tag after issue creation ──
assert_output_grep "idd-issue: tag_baseline bootstrap step"        "tag_baseline"           "$ISSUE"
assert_output_grep "idd-issue: baseline tag naming"                "idd-{N}-baseline"       "$ISSUE"
assert_output_grep "idd-issue: gated on auto_tag config"           "auto_tag"               "$ISSUE"
assert_output_grep "idd-issue: idempotent (tag exists → skip)"     "idempotent"             "$ISSUE"
assert_output_grep "idd-issue: graceful-skip on push failure"      "graceful-skip"          "$ISSUE"
# never abort the workflow on tag failure (warn-continue discipline)
assert_output_grep "idd-issue: tag failure never aborts"           "never abort"            "$ISSUE"

# ── idd-verify: verified tag on Aggregate PASS ──
assert_output_grep "idd-verify: tag_verified bootstrap step"       "tag_verified"           "$VERIFY"
assert_output_grep "idd-verify: verified tag naming"               "idd-{N}-verified"       "$VERIFY"
assert_output_grep "idd-verify: gated on auto_tag config"          "auto_tag"               "$VERIFY"
assert_output_grep "idd-verify: fires on Aggregate PASS"           "Aggregate PASS"         "$VERIFY"

# ── README: discoverability note ──
assert_output_grep "README: auto-tag convention documented"        "auto_tag"               "$README"
assert_output_grep "README: baseline/verified naming shown"        "idd-{N}-baseline"       "$README"

# ── #506: who pushes the verified tag. The block of Step 4.5 is run as the skill writes it. ──
# spec-example: idd-verify / where the verified tag goes
ROOT_ABS="$(cd "$PLUGIN_ROOT" && pwd)"; W="$(git_fixture_mktemp)" || exit 1
awk '/^### Step 4\.5/{s=1} s&&/^```bash/{f=1;next} f&&/^```/{exit} f' "$VERIFY" > "$W/tag.sh"
require "Step 4.5's block was found" grep -q 'git tag "$TAG"' "$W/tag.sh"
tagged() { # name state-file marker want [verdict] [config] → "<local> <remote>"
  local c r; r="$(git_fixture_mktemp)" || exit 1; c="$(git_fixture_mktemp)" || exit 1
  git_fixture_init "$r" --bare; git_fixture_init "$c"
  git -C "$c" commit -q --allow-empty -m x; git -C "$c" remote add origin "$r"; mkdir -p "$c/.claude/.idd/state"
  [ "$2" = no ] || echo '{}' > "$c/.claude/.idd/state/$2"
  [ "$3" = no ] || printf '{"active":true,"by":"idd-all","started_at":"%s"}' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$c/.claude/.idd/state/unattended.json"
  [ -z "${6:-}" ] || printf '%s\n' "$6" > "$c/.claude/.idd/local.json"
  sed "s|'<PASS_OR_FAIL>'|'${5-PASS}'|" "$W/tag.sh" > "$W/filled.sh"   # what whoever runs the block does
  (cd "$c" && ISSUE_NUMBERS=42 CLAUDE_PLUGIN_ROOT="$ROOT_ABS" bash "$W/filled.sh" > "$W/out" 2>&1)
  assert_eq "$1" "$4" "$(git -C "$c" tag | tr -d '\n') $(git -C "$r" tag | tr -d '\n')"; }
tagged "a person ran idd-verify: tagged and pushed" no no "idd-42-verified idd-42-verified"
tagged "led by /idd-all, attended: local only" idd-all-run-42.json no "idd-42-verified "
tagged "led by /idd-all, unattended: local only" idd-all-run-42.json yes "idd-42-verified "
tagged "unattended without a run state: local only" no yes "idd-42-verified "
tagged "a run of another issue: pushed" idd-all-run-41.json no "idd-42-verified idd-42-verified"
tagged "the verdict is FAIL: no tag, here or on the remote (#891)" no no " " FAIL
tagged "no verdict in the call: no tag either (#891)" no no " " ""
tagged "the placeholder was not filled in: no tag either (#891)" no no " " "<PASS_OR_FAIL>"
export AGGREGATE_VERDICT=PASS; tagged "a verdict from outside the block does not count (#891)" no no " " "<PASS_OR_FAIL>"; unset AGGREGATE_VERDICT
tagged "auto_tag.enabled is false: no tag, here or on the remote (#891)" no no " " PASS '{"auto_tag": {"enabled": false}}'
assert_output_grep "… and the step says so" "auto_tag disabled" "$W/out"
tagged "auto_tag.enabled is true: tagged and pushed" no no "idd-42-verified idd-42-verified" PASS '{"auto_tag": {"enabled": true}}'
tagged "auto_tag without enabled: on, as the default" no no "idd-42-verified idd-42-verified" PASS '{"auto_tag": {"push_remote": "origin"}}'

print_summary "auto-tag (#85)"
