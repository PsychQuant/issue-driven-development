#!/usr/bin/env bash
# dispatch-model suite (#205, #207, #219, #264; written when the changes were archived, #482) — which model the agents of
# idd-verify and of the diagnose fan-out run on, and which backend idd-verify takes. The model block of the skill is run
# as it is written; the backend chain is pseudo-code that a model follows, so its version test is run and its text read.
# The two kinds of agent of #515 are text that a model follows too: what is read is which list names an agent, that the
# skills point at the lists, and which reports have the line about such agents.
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

echo "dispatch-model: an agent that does the main agent's own work"
PAR="$PLUGIN/references/parallel-orchestration.md"; WRAP="$PLUGIN/references/spec-wrapper.md"
ALL="$PLUGIN/skills/idd-all/SKILL.md"; CHAIN_SKILL="$PLUGIN/skills/idd-all-chain/SKILL.md"; IMPL="$PLUGIN/skills/idd-implement/SKILL.md"
COPIES="$PLUGIN/references/spectra-skills"
part() { # file, heading → the text below that heading, up to the next heading of its level or above
  awk -v h="$2" 'function level(x) {match(x, /^#+/); return RLENGTH}
    !f {if ($0 == h) {f = 1; n = level(h)}; next}
    /^```/ {code = !code} !code && /^#+ / && level($0) <= n {exit} {print}' "$1"
}
names() { sed -n 's/^- \*\*\([^*]*\)\*\*.*/\1/p' <<<"$1"; }   # the kinds of agent that a list names
MODELS="$(part "$PAR" '## Dispatch model')"
READS="$(part "$PAR" '### Agents that read and report (#205)')"
WORKS="$(part "$PAR" "### Agents that do the main agent's own work (#515)")"
assert_eq "the section has the two lists and what is said about such agents" \
  "### Agents that read and report (#205)|### Agents that do the main agent's own work (#515)|### What is said about them (#515)|" \
  "$(grep '^### ' <<<"$MODELS" | tr '\n' '|')"
assert_grep "no agent inherits the session's model" "永不隱式繼承" "$MODELS"
assert_grep "both lists are closed" "Both lists are closed" "$MODELS"
assert_grep "the section makes no skill run issues at the same time" "It does not make any skill run issues at the same time" "$MODELS"

# spectra-scenario: parallel-orchestration / The work of the agent decides its model / which list names an agent
assert_eq "these agents read and report" "verify reviewer
Devil's Advocate
driver of the cross-model seat
fan-out investigator
fan-out synthesis
fan-out skeptic
\`spectra-audit\` lens" "$(names "$READS")"
assert_eq "these agents do the main agent's own work" "whole issue
diagnosis
plan
implementation
fix of a verify finding
sync of a delta spec into the main specs" "$(names "$WORKS")"
assert_eq "no kind of agent is on both" "" "$(printf '%s\n' "$(names "$READS")" "$(names "$WORKS")" | sed '/^$/d' | sort | uniq -d)"
assert_grep "the first list takes IDD_AGENT_MODEL" '`model` is the value of `IDD_AGENT_MODEL`, and `opus` when it is not set' "$READS"
assert_grep "the second takes the family of the session" "\`model\` is the family of the session's model at the moment of dispatch" "$WORKS"
FAMILIES="$(sed -n 's/^  \([a-z|]*\)) : ;;.*/\1/p' <<<"$BLOCK" | tr '|' ' ')"
assert_true "the names idd-verify takes can be read" "[ -n \"\$FAMILIES\" ]"
for m in $FAMILIES; do assert_grep "… $m is a family it can name" "\`$m\`" "$WORKS"; done
assert_grep "… without IDD_AGENT_MODEL" '`IDD_AGENT_MODEL` is not read' "$WORKS"
assert_grep "… and without an effort" 'no `effort` is passed' "$WORKS"
for c in 'none of these four' '`CLAUDE_CODE_SUBAGENT_MODEL_FORCE` is on' 'The user named a model'; do assert_grep "exception: $c" "$c" "$WORKS"; done

# spectra-scenario: parallel-orchestration / A `[P]` task of a change
LINK='parallel-orchestration.md#dispatch-model'
for f in "$WRAP" "$ALL" "$IMPL"; do
  assert_eq "$(basename "$(dirname "$f")")/$(basename "$f"): one line says which model a [P] task gets" 1 \
    "$(grep -F '[P]' "$f" | grep -F "$LINK" | grep -cF '#515')"
done
assert_grep "… spec-wrapper.md in step 4, where it calls spectra-apply" "$LINK" "$(part "$WRAP" '## 4. Apply')"
assert_grep "… /idd-all where it calls spectra-apply" "$LINK" "$(part "$ALL" '#### Step 3b.4: Apply')"
P_LINE="$(grep -F 'dispatch consecutive `[P]` tasks' "$COPIES/spectra-apply/SKILL.md")"
assert_grep "the reference copy of spectra-apply says the same" '#515' "$P_LINE"
refute_grep "… and no longer sends a [P] task to IDD_AGENT_MODEL" 'IDD_AGENT_MODEL' "$P_LINE"
S_LINE="$(grep -F 'invoke spectra-sync-specs' "$COPIES/spectra-archive/SKILL.md")"
assert_grep "the reference copy of spectra-archive syncs on the family of the session" '#515' "$S_LINE"
refute_grep "… and no longer on opus" 'model: "opus"' "$S_LINE"
assert_grep "the agents of spectra-audit stay with #205" '(`IDD_AGENT_MODEL` else `opus`; #205' "$(cat "$COPIES/spectra-audit/SKILL.md")"
for f in "$ALL" "$CHAIN_SKILL" "$IMPL" "$DIAG" "$VERIFY"; do
  assert_grep "$(basename "$(dirname "$f")") points at the second list" '#515' "$(grep -F "$LINK" "$f")"
done

# spectra-scenario: parallel-orchestration / The report names the agents and their model / the reports with an Agents line
PHASE6="$(part "$ALL" '### Phase 6: Report and Stop (mode-aware)')"
template() { # first line → the report template that begins with it
  awk -v want="$1" '/^```/ {b = !b; n = 0; hit = 0; next} b {n++; if (n == 1) hit = ($0 == want)} b && hit' <<<"$PHASE6"
}
keys() { template "$1" | grep -oE '^ *(Done|Verify|Agents|Stopped|Next|Undo):' | tr -d ' \n'; }
assert_eq "everything done: after the steps, before Undo:" 'Done:Agents:Undo:' "$(keys '✓ idd-all #${N} — ${TITLE}')"
assert_eq "stopped: after the steps, before Stopped:" 'Done:Agents:Stopped:Next:Undo:' "$(keys '✓ idd-all #${N} — ${TITLE} (stopped)')"
assert_eq "--review on the PR path, also in a cloud session" 'Verify:Agents:Next:' "$(keys '✓ idd-all complete (PR mode, --review)')"
assert_eq "--review on direct-commit" 'Verify:Agents:Next:' "$(keys '✓ idd-all complete (direct-commit mode — HITL, --review)')"
assert_eq "a meeting issue: no such line" 'Next:' "$(keys '✓ idd-all stopped (type=meeting)')"
AGENTS="$(grep -E '^ *Agents:' <<<"$PHASE6")"
assert_eq "each line says how many, the family and the work" 4 "$(grep -cF '${K} on ${FAMILY} (${WORK})' <<<"$AGENTS")"
assert_eq "… and how many are still on the model from before" 4 "$(grep -cF '${K2} still on ${OLD_FAMILY} (${WORK2})' <<<"$AGENTS")"
assert_eq "… and is left out when there was none" 4 "$(grep -cF "(only when an agent did the main agent's own work;" <<<"$AGENTS")"
assert_grep "the report of /idd-all-chain has the line too" '`Agents:`' "$(part "$CHAIN_SKILL" '### Phase 4: Final report and stop')"
print_summary dispatch-model
