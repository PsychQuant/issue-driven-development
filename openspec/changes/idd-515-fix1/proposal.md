**GitHub-side tracker**: #515

## Problem

#515 的 verify 第 1 輪有一列 Blocking：`references/parallel-orchestration.md` 要主 agent 把無人值守的訊號交給每一支「跑會發問的 skill」的 agent，沒有限定在無人值守的 run。使用者在場時，問題因此不會交到他手上，工作照猜的往下做。沒有 requirement 寫到這件事，`idd-pr-hitl-modes` 則要求有人在場時照常問。

另外有幾件小的：接手計畫的 agent 做不了 `/idd-plan` 的核准；有三種寫在 IDD 文字裡的 agent 不在兩份清單上；`Agents:` 那一行寫不出規則允許的幾種情況；測試只查那一行有沒有連結，不查它說用哪個 model。

## Root Cause

- 那一句只想到 agent 沒辦法發問，沒有想到使用者在場時，主 agent 可以自己問。
- requirement 說「每一支 agent」，沒有說是用 `agent()` 或 `Agent()` 派出的那些；`CLAUDE_CODE_SUBAGENT_MODEL_FORCE` 的例外只寫給其中一份清單。
- 報告那一行照「只有一個 model，或換過一次」設計，而規則還允許使用者指定 model。

## Proposed Solution

- 有人在場時，會發問的 skill 由主 agent 自己跑，只把沒有問題要問的工作交出去。agent 還是碰到問題時，停下並交回。只有 run 本身無人值守時，agent 才能跑這樣的 skill，prompt 帶 `UNATTENDED MODE`，不呼叫 `mark_unattended`。
- `/idd-plan` 不交出去，agent 只能寫計畫的草稿。
- 清單加兩種 agent：`/idd-plan` 的 Explore agent（只讀）、代跑 `/idd-issue` 或 `/idd-clarify` 的 agent（代替主 agent）。skill 自己用 `context: fork` 開的 agent 不在這條 requirement 內。
- `Agents:` 一個 model 一段，和主 session 不同時寫原因；說不準時印 `Agents: not known`。
- 寫明三件事：沒有帶 `effort` 時會跟著主 session 選的 effort，後續訊息不會換 model，agent 再派 agent 時照它自己的 model。
- 測試改成連同那一行說用哪個 model 一起查。

## Non-Goals

- 不帶 `effort`，也不加設定。
- 不把 `Agents:` 的數字寫進 run 的紀錄檔。
- 不改 `references/unattended-contract.md` 與 `idd-diagnose-clarity-gate` 的條文。

## Success Criteria

- 「Dispatch model」一節裡，提到無人值守訊號的每一行都限定在無人值守的 run。
- 任何一個派 agent 的地方把 model 的規則寫反，或刪掉要說的話，`dispatch-model` suite 都會失敗。

## Impact

- Affected specs: `parallel-orchestration`
- Affected code:
  - Modified: plugins/issue-driven-dev/references/parallel-orchestration.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-plan/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/dispatch-model/test.sh
