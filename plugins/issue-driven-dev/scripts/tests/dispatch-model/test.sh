#!/usr/bin/env bash
# dispatch-model suite (#205, #207, #219, #264; written when the changes were archived, #482) — which model the agents of
# idd-verify and of the diagnose fan-out run on, and which backend idd-verify takes. The model block of the skill is run
# as it is written; the backend chain is pseudo-code that a model follows, so its version test is run and its text read.
# The two kinds of agent of #515 are text that a model follows too: what is read is which list names an agent, what each
# place that dispatches says about the model, who asks the user, and which reports have the line about such agents.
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
PLAN_SKILL="$PLUGIN/skills/idd-plan/SKILL.md"; COPIES="$PLUGIN/references/spectra-skills"
part() { # file, heading → the text below that heading, up to the next heading of its level or above
  awk -v h="$2" 'function level(x) {match(x, /^#+/); return RLENGTH}
    !f {if ($0 == h) {f = 1; n = level(h)}; next}
    /^```/ {code = !code} !code && /^#+ / && level($0) <= n {exit} {print}' "$1"
}
names() { sed -n 's/^- \*\*\([^*]*\)\*\*.*/\1/p' <<<"$1"; }   # the kinds of agent that a list names
MODELS="$(part "$PAR" '## Dispatch model')"
READS="$(part "$PAR" '### Agents that read and report (#205)')"
WORKS="$(part "$PAR" "### Agents that do the main agent's own work (#515)")"
TOLD="$(part "$PAR" '### What is said about them (#515)')"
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
\`spectra-audit\` lens
Explore agent of \`/idd-plan\`" "$(names "$READS")"
assert_eq "these agents do the main agent's own work" "whole issue
filing or clarifying an issue
diagnosis
draft of a plan
implementation
fix of a verify finding
sync of a delta spec into the main specs" "$(names "$WORKS")"
assert_eq "no kind of agent is on both" "" "$(printf '%s\n' "$(names "$READS")" "$(names "$WORKS")" | sed '/^$/d' | sort | uniq -d)"
assert_grep "the first list takes IDD_AGENT_MODEL" '`model` is the value of `IDD_AGENT_MODEL`, and `opus` when it is not set' "$READS"
assert_grep "the second takes the family of the session" "\`model\` is the family of the session's model at the moment of dispatch" "$WORKS"
FAMILIES="$(sed -n 's/^  \([a-z|]*\)) : ;;.*/\1/p' <<<"$BLOCK" | tr '|' ' ')"
assert_true "the names idd-verify takes can be read" "[ -n \"\$FAMILIES\" ]"
for m in $FAMILIES; do assert_grep "… $m is a family it can name" "\`$m\`" "$WORKS"; done
assert_grep "… whatever its size, without IDD_AGENT_MODEL" 'The size of the work does not matter. `IDD_AGENT_MODEL` is not read.' "$WORKS"
assert_grep "… and without an effort, so that of the session counts" "No \`effort\` is passed: on the session's own model the agent works at the effort picked in the session" "$WORKS"
assert_grep "exception: no name to pass" '- The family of the session is none of these four: leave `model` out and say so.' "$WORKS"
assert_grep "exception: a model of the user" '- The user named a model for such an agent in the conversation: use that one.' "$WORKS"
FORCE="$(grep -F 'CLAUDE_CODE_SUBAGENT_MODEL_FORCE' <<<"$MODELS")"
assert_grep "a forced model counts for both lists" 'no `model` can be passed to an agent of either list. Say which model the agents run on.' "$FORCE"
assert_grep "an agent of the second list that dispatches one goes by its own model" 'An agent that dispatches one of these itself takes its own model for that of the session.' "$WORKS"
assert_grep "an agent that a skill starts by its frontmatter is on neither list" 'because a skill has `context: fork`, such as `spectra-verify`, is not dispatched this way and is on neither.' "$MODELS"
assert_grep "a [P] task belongs to the implementation" 'an agent for one `[P]` task of `spectra-apply` included' "$(grep -F '**implementation**' <<<"$WORKS")"
refute_grep "… and not to the agents that read and report" '[P]' "$READS"
assert_grep "a part of a diagnosis belongs to the diagnosis" 'or a part of one: reading the code for it, or writing its draft; that is no fan-out' "$(grep -F '**diagnosis**' <<<"$WORKS")"

# spectra-scenario: parallel-orchestration / An agent cannot ask the user / who runs a skill that asks questions
ASKS="$(grep -F 'An agent cannot ask the user anything.' <<<"$WORKS")"
MARKS="$(grep -F 'read the marker of a folder' <<<"$WORKS")"
assert_grep "attended: the main agent runs a skill that asks" 'In an attended run the main agent therefore runs the skills that ask questions itself, those of a whole issue included, hands over only work without a question in it, and gives no agent an unattended signal.' "$ASKS"
assert_grep "… and of a diagnosis only a part can be handed over" 'Of a diagnosis, such work is reading the code or writing the draft.' "$ASKS"
assert_grep "… and an agent that meets a question hands it back" 'An agent that meets a question all the same stops and hands it back.' "$ASKS"
assert_grep "unattended: an agent may run it, and its prompt has the directive" 'Only when the run itself is unattended may an agent run such a skill, with the `UNATTENDED MODE` directive in its prompt' "$ASKS"
assert_grep "… a folder shared with the run is marked by the run only" 'In a folder that the agent shares with the run, only the run sets it' "$MARKS"
assert_grep "… an agent in its own folder marks that one" 'In a folder of its own, such as a clone, the agent of an unattended run calls `mark_unattended` there before it starts.' "$MARKS"
assert_grep "… and clears it when its Not sent: lines are handed over" 'At its end it hands over the `Not sent:` lines of that folder, for the report of the run, and then calls `clear_unattended` there.' "$MARKS"
assert_eq "no other line of the section gives an agent the signal" "$ASKS
$MARKS" "$(grep -iE 'unattended (signal|mode)|mark_unattended' <<<"$MODELS")"
SIGNAL="$(part "$PLUGIN/references/unattended-contract.md" '## 判成有人在場，但沒有人能回答（#422）')"
assert_grep "the contract: no signal in an attended run" '- 有人在場的 run 不給 agent 任何訊號：會發問的 skill 由主 agent 自己跑（[`parallel-orchestration.md`](parallel-orchestration.md#dispatch-model)，#515）。' "$SIGNAL"
assert_grep "… the directive in an unattended one" '- run 本身無人值守時，代跑的一方負責設訊號：prompt 或 args 帶 `UNATTENDED MODE` directive' "$SIGNAL"
assert_grep "… the marker in the agent's own folder" '在自己的資料夾（例如另一個 clone）工作的 agent 先在那裡 `mark_unattended`，做完先交回那裡的 `Not sent:` 各行，再 `clear_unattended`。' "$SIGNAL"
assert_grep "… and not in a shared one" '與 run 共用的資料夾只由 run 設標記' "$SIGNAL"
assert_eq "… and no other line of it sets one" 1 "$(grep -cE 'mark_unattended|IDD_ALL_UNATTENDED' <<<"$SIGNAL")"
assert_grep "/idd-plan is not handed over in any run" '`/idd-plan` itself is not handed over' "$(grep -F '**draft of a plan**' <<<"$WORKS")"

# Each place that dispatches such an agent: one line has the link, #515 and the rule in these words, so that a line that
# names the other model is not taken for it.
LINK='parallel-orchestration.md#dispatch-model'
says() { # name, text, the words
  assert_eq "$1" 1 "$(grep -F "$LINK" <<<"$2" | grep -F '#515' | grep -cF -- "$3")"
}
# spectra-scenario: parallel-orchestration / A `[P]` task of a change
says "spec-wrapper.md step 4: a [P] task gets the family of the session" "$(part "$WRAP" '## 4. Apply')" \
  '它把 `[P]` task 派給 agent 時，每一支都寫明 `model`，用主 session 當下的 model 家族，不用 `IDD_AGENT_MODEL`'
says "/idd-implement Step 3: the same, also for an agent that implements" "$(part "$IMPL" '### Step 3: TDD 執行 + Task tracking（v2.90.0+ #209: superpowers delegation）')" \
  '實作、寫測試或 `spectra-apply` 的 `[P]` task 交給另一支 agent 時，派的時候寫明 `model`，用主 session 當下的 model 家族，不用 `IDD_AGENT_MODEL`'
says "/idd-all Step 3b.4: the same" "$(part "$ALL" '#### Step 3b.4: Apply')" \
  "dispatches an agent for a \`[P]\` task, name its \`model\`: the family of the session's model, not \`IDD_AGENT_MODEL\`"
says "/idd-all: the work of a phase" "$(cat "$ALL")" '派的時候寫明 `model`，用主 session 當下的 model 家族，並說一句派了什麼、用哪個 model'
says "… and not a reviewer" "$(cat "$ALL")" '第二份清單（#515）。reviewer 不在內。'
says "… and in an attended run only what has no question in it" "$(cat "$ALL")" '有人在場時只交出沒有問題要問的部分，`/idd-diagnose` 這類會發問的 skill 由你自己跑。'
says "/idd-all-chain: a part of the chain" "$(cat "$CHAIN_SKILL")" "is dispatched with an explicit \`model\`, the family of the session's model"
says "/idd-diagnose: a diagnosis that is no fan-out" "$(cat "$DIAG")" '它用主 session 當下的 model 家族，不用 `IDD_AGENT_MODEL`'
says "… which is handed over whole only in an unattended run" "$(cat "$DIAG")" '只有無人值守的 run 才把整個診斷交給一支 agent；有人在場時只交出讀程式或寫草稿。'
says "/idd-verify: the fix of a finding" "$(cat "$VERIFY")" '不用 `$AGENT_MODEL`，用主 session 當下的 model 家族'
says "/idd-plan: the draft of a plan" "$(cat "$PLAN_SKILL")" '計畫的草稿交給另一支 agent 寫時，派的時候寫明 `model`，用主 session 當下的 model 家族'
says "… and the Explore agent before it" "$(cat "$PLAN_SKILL")" '先讀程式碼的 Explore agent 照 `IDD_AGENT_MODEL`：'
P_LINE="$(grep -F 'dispatch consecutive `[P]` tasks' "$COPIES/spectra-apply/SKILL.md")"
assert_grep "the reference copy of spectra-apply says the same" "each carrying an explicit \`model\`: the family of the session's model" "$P_LINE"
refute_grep "… and no longer sends a [P] task to IDD_AGENT_MODEL" 'IDD_AGENT_MODEL' "$P_LINE"
S_LINE="$(grep -F 'invoke spectra-sync-specs' "$COPIES/spectra-archive/SKILL.md")"
assert_grep "the reference copy of spectra-archive syncs on the family of the session" "model: the family of the session's model" "$S_LINE"
refute_grep "… and no longer by IDD_AGENT_MODEL" 'IDD_AGENT_MODEL' "$S_LINE"
assert_grep "the agents of spectra-audit stay with #205" '(`IDD_AGENT_MODEL` else `opus`; #205' "$(cat "$COPIES/spectra-audit/SKILL.md")"

# spectra-scenario: parallel-orchestration / The session changes model while an agent runs
assert_grep "at dispatch: the work, the issue and the model" '**At dispatch**, one sentence: what the agent does, for which issue, and its model' "$TOLD"
assert_grep "after a change of model: the next message names the agents on the old one" 'the next message names the agents that still run on the old one' "$TOLD"
assert_grep "… and a later message with more work does not change it" 'also when a later message gives it more work' "$TOLD"
assert_grep "… and it is left running" 'It is not stopped and not started again' "$TOLD"
assert_grep "… and the next one is on the new family" 'Agents dispatched from then on carry the new family' "$TOLD"

# spectra-scenario: parallel-orchestration / The report names the agents and their model / what the line says
REPORTED="$(grep -F '**In the report**' <<<"$TOLD")"
assert_grep "one entry for each model, with the reason for another one" 'It counts the agents that the main agent dispatched itself, one entry for each model. An entry on another model than the session has when the report is printed says why: `Agents: 2 on fable (diagnosis, implementation); 1 on sonnet (tests; named by the user)`' "$REPORTED"
assert_grep "… also when the session changed after the dispatch" '`Agents: 1 on opus (implementation; dispatched before the session changed to fable); 1 on fable (fix)`' "$REPORTED"
assert_grep "a family without a name is default, with that reason" '`Agents: 1 on default (fix; the family of the session has no name to pass)`' "$REPORTED"
assert_grep "numbers that nobody can tell are not taken for none" 'the line is `Agents: not known`. No line when there was none.' "$REPORTED"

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
assert_eq "the four are left out when there was none" 4 "$(grep -cE "^ *Agents: +\\$\\{AGENTS\\} +\\(left out when there was none\\)$" <<<"$PHASE6")"
assert_grep "a meeting issue has no such line" 'a meeting issue has none' "$REPORTED"
assert_eq "/idd-all says so where the templates are" 1 "$(grep -F "$LINK" <<<"$PHASE6" | grep -F '`Agents: not known`' | grep -cF '沒有派過就不印')"
assert_grep "the report of /idd-all-chain has the line too" '派過代替主 agent 做事的 agent 時，加一行 `Agents:`，寫法與 `/idd-all` 的報告相同，數字是整條 chain 的合計；沒有派過就不印（#515）' "$(part "$CHAIN_SKILL" '### Phase 4: Final report and stop')"
print_summary dispatch-model
