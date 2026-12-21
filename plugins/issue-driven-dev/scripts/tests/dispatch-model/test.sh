#!/usr/bin/env bash
# dispatch-model suite (#205, #207, #219, #264; written when the changes were archived, #482) — which model the agents of
# idd-verify and of the diagnose fan-out run on, and which backend idd-verify takes. The model block of the skill is run
# as it is written; the backend chain is pseudo-code that a model follows, so its version test is run and its text read.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
VERIFY="$PLUGIN/skills/idd-verify/SKILL.md"; DIAG="$PLUGIN/skills/idd-diagnose/SKILL.md"
BLOCK="$(awk '/^```bash$/{b=1; buf=""; next} b && /^```$/{b=0; if (buf ~ /AGENT_MODEL="\$\{IDD_AGENT_MODEL/) {printf "%s", buf; exit} next} b {buf = buf $0 "\n"}' "$VERIFY")"
assert_true "idd-verify has the block that resolves the model" "[ -n \"\$BLOCK\" ]"
model() { OUT=$(env -u IDD_AGENT_MODEL ${1:+IDD_AGENT_MODEL="$1"} bash -c "$BLOCK"'
printf "%s" "$AGENT_MODEL"' 2>&1); RC=$?; }

echo "dispatch-model: idd-verify"
# spectra-scenario: idd-verify / dispatch model defaults to opus
model ""; assert_eq "not set: opus" "opus|0" "$OUT|$RC"
for m in sonnet haiku fable; do model $m; assert_eq "$m is taken" "$m|0" "$OUT|$RC"; done
model gpt-4; assert_exit "a value outside the list stops" 64 "$RC"; assert_grep "… and the message names the accepted ones" "sonnet | opus | haiku | fable" "$OUT"
assert_eq "every reviewer of the manual fan-out names the model" "" "$(awk '/^Agent\(\{/{a=1; m=0; n=NR} a && /model: *"\$\{AGENT_MODEL\}"/{m=1} a && /^\}\)/{if (!m) print n; a=0}' "$VERIFY")"
assert_grep "the engine gets the same model" 'agentModel: $AGENT_MODEL' "$(cat "$VERIFY")"

echo "dispatch-model: the backend of idd-verify"
MIN="$(sed -n 's/^MIN_PAI="\([^"]*\)".*/\1/p' "$VERIFY" | head -1)"
assert_eq "the lowest engine version is the one the spec names" "2.19.0" "$MIN"
# PR #853 review: the version test of the chain itself is run, not only its constant read. The skill asks
# `plugin-dirs.py locate --min "$MIN_PAI"` (#824), so that is what runs here, on a directory declared for it.
assert_grep "the chain asks plugin-dirs.py for the engine, with the lowest version" 'locate --plugin parallel-ai-agents --marketplace parallel-ai-agents --min "$MIN_PAI"' "$(cat "$VERIFY")"
VW=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$VW"' EXIT
takes() { # version → canonical when the engine of that version is taken, else manual
  mkdir -p "$VW/$1/.claude-plugin"
  printf '{"name":"parallel-ai-agents","version":"%s"}' "$1" > "$VW/$1/.claude-plugin/plugin.json"
  local st; st=$(IDD_PLUGIN_DIRS="$VW/$1" python3 -I "$PLUGIN/scripts/plugin-dirs.py" locate --plugin parallel-ai-agents \
    --marketplace parallel-ai-agents --min "$MIN" | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["status"])')
  if [ "$st" = ok ]; then echo canonical; else echo manual; fi
}
assert_eq "2.18.9 → manual fan-out" manual "$(takes 2.18.9)"
assert_eq "2.19.0 → the engine" canonical "$(takes 2.19.0)"
assert_eq "2.20.1 → the engine" canonical "$(takes 2.20.1)"
assert_eq "2.9.0 is older than 2.19.0 → manual fan-out" manual "$(takes 2.9.0)"
CHAIN="$(sed -n '/^\*\*Backend 解析鏈/,/^\*\*customLenses/p' "$VERIFY")"
assert_grep "the installed engine comes first" "Tier 1 — canonical" "$CHAIN"
assert_grep "the manual fan-out comes second" "Tier 2 — manual fan-out" "$CHAIN"
refute_grep "there is no third" "Tier 3" "$CHAIN"
assert_file_absent "no copy of the engine is kept in the plugin" "$PLUGIN/skills/idd-verify/workflows/ensemble-workflow.js"

echo "dispatch-model: the diagnose fan-out"
# spectra-scenario: parallel-orchestration / fan-out dispatch never inherits the session model
FAN="$(grep -F '多子系統平行 fan-out' "$DIAG")"
assert_grep "it takes the rule of idd-verify" "IDD_AGENT_MODEL" "$FAN"
assert_grep "… and names the default" "opus" "$FAN"
assert_grep "the contract says that no agent inherits the session's model" "永不隱式繼承" "$(cat "$PLUGIN/references/parallel-orchestration.md")"
print_summary dispatch-model
