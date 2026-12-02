**GitHub-side tracker**: #623（verify 第 17 輪的修正）

## Why

#623 第 17 輪 verify 找到三項（都站在 PARTIALLY 列後面）：搬移後換進來的一般檔刪不掉時，清空重新取得檔案身分，沒有沿用搬移後看到的那一個，兩步之間名稱若又被換掉，清空的會是別的檔；Phase 4 的檢查去掉引號，分不出 `"$CWD"`、`$CWD` 與 `'$CWD'`；寫入追蹤沒有記錄 `rmdir`。

## What Changes

- `close-stage.py`：清除舊答案的函式可以接收搬移後看到的檔案身分，清空前以它比對；名稱若已換成別的檔就不清空，警告說舊答案可能還在。
- 規格 `idd-pr-hitl-modes`：同上；兩個 Example 的說法跟著改。
- 測試：兩步之間名稱換成別的檔時不清空；Phase 4 的呼叫以保留引號的 shell 字詞比對；追蹤記錄 `rmdir`，並驗證是相對名稱、在狀態目錄裡。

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
