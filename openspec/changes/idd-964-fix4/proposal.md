**GitHub-side tracker**: #964

## Problem

#964 的 verify 第 4 輪沒有找到程式邏輯的錯誤。其中五列要改規格或 skill 說的話，這個 change 處理它們：

- 回填與統計的區塊把執行檔的錯誤照樣傳出來，規格沒有寫。錯誤被藏起來正是這張 issue 的一半。
- 問使用者要不要寫入之前要說的事，requirement 漏了 Agent 名稱是固定值。skill 有說。
- `/idd-route:stats` 沒有說回填的紀錄不把 `HIGH` 與 `CRITICAL` 算進 blocking，也沒有說 Agent 是固定的名稱。讀者會把 `0.00` 當成結果。
- 問之前只說了含 `Verify:` 的留言會被當成報告，requirement 要求說出三種字樣。
- `### Recommended Agent` 的樣板寫 `<merge_rate>%`，執行檔給的是 0 到 1 的小數。照字面填，全部合併會變成 `1%`。

其餘的列只補測試，沒有改到 requirement，不在這個 change 裡。

## Root Cause

- 測試在整份 skill 裡找字串，看不出句子在哪裡；規格的句子也沒有逐句對過測試。這一輪把每一句 SHALL 與 Example 的每一列各對到一項檢查，對照表寫在這一輪的 Implementation Plan 留言。

## Proposed Solution

- requirement「The blocks that call idd-route run as written against the pinned version」加一句：執行檔的答案、訊息與結束碼照樣傳出來。區塊不改，它們本來就是這樣。
- requirement「Step 3.7 shows the answer and the exit code of the binary」加一句：那一節的 merge rate 是百分比。
- requirement「A backfill shows its counts before it writes」補上 Agent 名稱與 blocking 的算法。
- 兩個 skill 與 Step 3.7 的樣板照著改字。

## Non-Goals

- 不改 `PsychQuant/idd-route-swift`：執行檔仍然寫固定的名稱，也仍然不數 `HIGH` 與 `CRITICAL`。

## Success Criteria

- 說明移到問句之後、或整段不說，測試就失敗。
- 替區塊的呼叫加 `|| true` 或 `2>/dev/null`，測試就失敗。

## Impact

- Affected specs: `idd-route-calls`
- Affected code:
  - Modified: plugins/idd-route/skills/idd-route-backfill/SKILL.md, plugins/idd-route/skills/idd-route-stats/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/scripts/tests/idd-route-blocks/test.sh, docs/commands.md, plugins/idd-route/CHANGELOG.md, plugins/issue-driven-dev/CHANGELOG.md
