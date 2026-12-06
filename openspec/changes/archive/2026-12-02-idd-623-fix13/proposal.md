**GitHub-side tracker**: #623（verify 第 13 輪的修正）

## Why

#623 第 13 輪 verify 找到：搬移後發現名稱上的不是自己寫的檔時，清除舊答案的函式只移除一般檔，換進來的若是連結就會留下，之後的 gate 看到它又會拒絕寫入（站在 PARTIALLY 列後面）；Phase 4 的測試把註解裡的呼叫也算進去；清除舊答案的失敗分支沒有驗證相對名稱。

## What Changes

- `close-stage.py`：搬移後名稱上的項目不是自己寫的檔時，不論型別都依名稱移除（連結移除、不跟過去），再當成寫入失敗。
- 規格 `idd-pr-hitl-modes`：同上；兩個 Example 的說法跟著改。
- 測試：暫存名稱被換成連結時，名稱上什麼都不留；搬移失敗後移除舊答案、移除不了時重新開檔清空，這些步驟也記錄並驗證是相對名稱、在狀態目錄裡；Phase 4 的區塊只看不是註解的指令行。

## Non-Goals

- 第 3–6、8–10、12–16 列（另開 follow-up，或交給 #622／#618）。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：同一個 requirement。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/stop-mode-log/test.sh
