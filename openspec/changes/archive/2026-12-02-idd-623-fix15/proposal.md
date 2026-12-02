**GitHub-side tracker**: #623（verify 第 15 輪的修正）

## Why

#623 第 15 輪 verify 找到四項（都站在 PARTIALLY 列後面）：搬移後名稱上的若是刪不掉的一般檔，程式走進目錄的分支，跳過受檢查的清空；Phase 4 的測試沒驗證呼叫的是 `close-stage.py`，也不認得以路徑呼叫的 `tee`；沒驗證暫存檔以 `O_CREAT`、`O_EXCL` 建立；空目錄的情況沒斷言警告。

## What Changes

- `close-stage.py`：搬移後名稱上的不是自己寫的項目，目錄用 `rmdir`（有東西就留下並說明），其他用 `unlink`；`unlink` 失敗時交給清除舊答案的函式，在它的檢查之後清空。
- 規格 `idd-pr-hitl-modes`：同上；Example 的說法跟著改。
- 測試：換進來的一般檔刪不掉時被清空；Phase 4 的呼叫要包含 `close-stage.py` 的路徑，以路徑呼叫的 `tee` 也算寫檔；記錄開檔的 flags，暫存檔要有 `O_CREAT` 與 `O_EXCL`；空目錄的情況斷言警告。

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
