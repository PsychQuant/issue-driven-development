**GitHub-side tracker**: #515

## Problem

#515 的 verify 第 2 輪沒有 Blocking，有一列 MEDIUM：上一次修正一律禁止 agent 用 `mark_unattended`，理由是標記屬於資料夾。這個理由只在 agent 與 run 共用資料夾時成立。agent 在自己的 clone 工作時，有些 bash 區塊只讀資料夾的標記，讀不到 prompt，所以把無人值守的 run 當成有人在場。`references/unattended-contract.md` 與 `idd-diagnose-clarity-gate` 的條文也和新規則不同。

另外有幾件小的：`Agents:` 那一行什麼時候要寫原因，沒有說是以哪個時間的 model 為準；requirement 沒有寫 `default`；兩個 skill 說可以把診斷交出去，沒有說限制；有些規則寫反了測試照樣通過。

## Root Cause

- 禁止標記的那一句沒有寫出它的前提。
- 上一次的 change 把契約與 clarity-gate 的條文列為不改，只查了有人在場的那一半。
- 測試只查一條規則的前半句，沒有查它怎麼結束。

## Proposed Solution

- 與 run 共用的資料夾只由 run 設標記。無人值守的 run 的 agent 在自己的資料夾工作時，在那裡設標記，做完交回那裡的 `Not sent:` 各行再清掉。有人在場的 run 不給 agent 任何訊號。
- 契約第 42 行與 clarity-gate 的那一段改成一致。
- `Agents:` 以印報告時主 session 的 model 為準，不同的那一段寫原因，包括派出之後才換 model 的。家族沒有名稱時寫 `default` 與原因。
- 替診斷讀程式或寫草稿的 agent 寫進第二份清單的 diagnosis。`/idd-all` 與 `/idd-diagnose` 的那兩句寫明有人在場時只交出這一部分。
- 測試查完整的一句。

## Non-Goals

- 不改讀標記的那三個區塊。
- 不改 `scripts/lib/unattended-state.sh`。

## Success Criteria

- 契約、兩份 spec 與 `references/parallel-orchestration.md` 對 agent 怎麼拿到訊號說的一樣。
- 報告列的 12 種寫反的改法，`dispatch-model` suite 都會失敗。

## Impact

- Affected specs: `parallel-orchestration`, `idd-diagnose-clarity-gate`
- Affected code:
  - Modified: plugins/issue-driven-dev/references/parallel-orchestration.md, plugins/issue-driven-dev/references/unattended-contract.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/dispatch-model/test.sh
