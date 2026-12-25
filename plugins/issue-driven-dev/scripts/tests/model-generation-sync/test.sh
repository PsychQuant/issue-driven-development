#!/usr/bin/env bash
# test.sh — drift-guard for the codex-channel dependency contract (#251 → #264).
#
# CONTRACT (v2 — #264 supersedes the #251 single-pin): IDD's tree contains NO
# vendored codex executable and NO model pin at all. The executable resolves
# from the parallel-ai-agents plugin cache (MIN_PAI ≥ 2.19.0, the
# codexModel/codexEffort contract floor); model/effort/max-time governance
# resolves from codex-pro's profile contract (MIN_CODEX_PRO ≥ 0.7.0,
# defaults.json + two profile.yaml layers; scripts/lib/codexprofile.py, #971)
# and is passed EXPLICITLY. A stale
# hard-pin, or a re-vendored bin/codex-call, fails here instead of drifting
# silently (the #251 failure class, now guarded one level up).
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
REPO_ROOT="$PLUGIN_ROOT/../.."
VERIFY="$PLUGIN_ROOT/skills/idd-verify/SKILL.md"
DIAGNOSE="$PLUGIN_ROOT/skills/idd-diagnose/SKILL.md"
ROUTE_RECOMMEND="$REPO_ROOT/plugins/idd-route/skills/idd-route-recommend/SKILL.md"
ROUTE_STATS="$REPO_ROOT/plugins/idd-route/skills/idd-route-stats/SKILL.md"
PLUGIN_JSON="$PLUGIN_ROOT/.claude-plugin/plugin.json"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"

assert_file_exists "idd-verify SKILL exists" "$VERIFY"
assert_file_exists "idd-diagnose SKILL exists" "$DIAGNOSE"
assert_file_exists "idd-route recommend SKILL exists" "$ROUTE_RECOMMEND"
assert_file_exists "idd-route stats SKILL exists" "$ROUTE_STATS"

# ── #264: no vendored executable — a re-vendor is a regression ──
if [ -e "$PLUGIN_ROOT/bin/codex-call" ]; then
  fail "no vendored codex-call in the tree" "bin/codex-call exists — the #264 dependency contract deletes it (executable belongs to pai)"
else
  pass "no vendored codex-call in the tree"
fi

# ── executable resolution: pai, version-gated at the codexModel contract floor ──
assert_output_grep "skill: pai codex-call resolution var"       'PAI_CODEX_CALL'        "$VERIFY"
assert_output_grep "skill: MIN_PAI gated at 2.19.0"             'MIN_PAI="2.19.0"'      "$VERIFY"

# ── #435: the prose around the chain says what the chain is ──
# #219 deleted the vendored fork, so the chain has two tiers (Tier 1 canonical,
# Tier 2 manual fan-out), and the floor named in prose is MIN_PAI. The heading,
# the chain label, one comment and the Engine-line example still described
# three tiers and 2.18.0.
assert_output_grep "skill: manual fan-out is labelled Tier 2"   '# Tier 2 — manual fan-out' "$VERIFY"
refute_output_grep "skill: no 'Tier 3' anywhere"                'Tier 3'                "$VERIFY"
refute_output_grep "skill: heading is not three-tier"           '三層解析'              "$VERIFY"
refute_output_grep "skill: chain label has no vendored tier"    'vendored fallback → manual' "$VERIFY"
assert_output_grep "skill: status line names the 2.19.0 floor"  'pai canonical 引擎（≥ 2.19.0' "$VERIFY"
refute_output_grep "skill: no '≥ 2.18.0' floor in prose"        '≥ 2.18.0'              "$VERIFY"
refute_output_grep "skill: Engine example is not 2.18.0"        'pai-ensemble 2.18.0'   "$VERIFY"

# ── governance resolution: codex-pro contract, fail-fast ──
# #971: one function resolves it; the skill asks for the values and does not parse the files by itself
PROFILE="$PLUGIN_ROOT/scripts/lib/codexprofile.py"
assert_file_exists "resolver exists" "$PROFILE"
assert_output_grep "resolver: MIN_CODEX_PRO gate"               'MIN_CODEX_PRO = "0.7.0"' "$PROFILE"
assert_output_grep "skill: the values come from the resolver"   'verify-round.py" codex-profile --cwd' "$VERIFY"
assert_output_grep "skill: the Engine line says what the seat ran with" '+ Codex (${CODEX_DESC})"' "$VERIFY"
assert_output_grep "skill: … on the manual fan-out too"          '+ Codex (${CODEX_DESC}, run_in_background)"' "$VERIFY"
refute_output_grep "skill: no second resolution"                'CP_DEFAULTS'           "$VERIFY"
refute_output_grep "resolver: no model name of its own"         'gpt-'                  "$PROFILE"
assert_output_grep "skill: reads codex-pro defaults.json"       'defaults.json'         "$VERIFY"
assert_output_grep "skill: canonical tier passes codexModel"    'codexModel'            "$VERIFY"
assert_output_grep "skill: one-step install instruction"        'claude plugin install codex-pro@codex-pro' "$VERIFY"

# ── install-time dependency wiring ──
assert_output_grep "plugin.json: codex-pro dependency declared" '"codex-pro"'           "$PLUGIN_JSON"

# ── zero model pins in IDD's tree (generation-neutral prose only) ──
refute_output_grep "idd-verify: no stale gpt-5.5 hard-pin"      "gpt-5.5"          "$VERIFY"
assert_output_grep "idd-verify: prose is generation-neutral"    "gpt-5.x"          "$VERIFY"
refute_output_grep "idd-verify: no hardcoded --model gpt-5 pin" '--model gpt-5'    "$VERIFY"

# ── idd-diagnose: candidate stays generation-neutral ──
refute_output_grep "idd-diagnose: old candidate name gone"      "codex-gpt-5.5-xhigh" "$DIAGNOSE"
assert_output_grep "idd-diagnose: codex-xhigh candidate"        "codex-xhigh"      "$DIAGNOSE"

# ── README + repo docs: same zero-pin contract (#267 — the file class that leaked) ──
README="$PLUGIN_ROOT/README.md"
WORKFLOWS="$REPO_ROOT/docs/workflows.md"
DIMENSIONS="$REPO_ROOT/docs/skill-dimensions.md"
assert_file_exists "plugin README exists" "$README"
assert_file_exists "docs/workflows.md exists" "$WORKFLOWS"
assert_file_exists "docs/skill-dimensions.md exists" "$DIMENSIONS"
refute_output_grep "README: no stale gpt-5.5 hard-pin"          "gpt-5.5"          "$README"
refute_output_grep "workflows.md: no stale gpt-5.5 hard-pin"    "gpt-5.5"          "$WORKFLOWS"
refute_output_grep "skill-dimensions.md: no stale gpt-5.5 hard-pin" "gpt-5.5"      "$DIMENSIONS"

# ── references: same neutrality contract ──
AGENT_ROUTING="$PLUGIN_ROOT/references/agent-routing.md"
EXT_DELEG="$PLUGIN_ROOT/references/external-agent-delegation.md"
assert_file_exists "agent-routing.md exists" "$AGENT_ROUTING"
assert_file_exists "external-agent-delegation.md exists" "$EXT_DELEG"
refute_output_grep "agent-routing: old candidate name gone"     "codex-gpt-5.5-xhigh" "$AGENT_ROUTING"
refute_output_grep "external-agent-delegation: no stale gpt-5.5" "gpt-5.5"         "$EXT_DELEG"

# ── idd-route: candidate renamed + migration note preserves history ──
refute_output_grep "idd-route recommend: old candidate gone"    "codex-gpt-5.5-xhigh" "$ROUTE_RECOMMEND"
assert_output_grep "idd-route recommend: codex-xhigh in defaults" "codex-xhigh"    "$ROUTE_RECOMMEND"
assert_output_grep "idd-route stats: migration note exists"     "Candidate 命名遷移" "$ROUTE_STATS"
assert_output_grep "idd-route stats: old records kept as history" "保留為歷史"       "$ROUTE_STATS"

print_summary "model-generation-sync"
