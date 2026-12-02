**GitHub-side tracker**: #623（verify 第 20 輪的修正）

## Why

#623 第 20 輪 verify 找到兩項（都站在 PARTIALLY 列後面）：原本的工作目錄可以搜尋但不能列出時，gate 進出 state 目錄後是照路徑回去，這個目錄在讀報告前的清理期間被改名，就回不去，後面相對的 `--cwd` 會解析到別處、改變判定；搬移失敗的測試在 gate 讀報告前就已經清掉舊答案，所以拿掉失敗後的清理也會通過。

## What Changes

- `close-stage.py`：`inside()` 在原本的目錄讀不了時，改用只需搜尋權限的開啟（Linux 的 `O_PATH`、macOS 的 `O_SEARCH`）保留描述符，用描述符回去；平台沒有這種開啟時才照路徑回去，規格寫明。
- 規格 `idd-pr-hitl-modes`：同上；Example 跟著改。
- 測試：`--cwd` 相對於一個只能搜尋的目錄，該目錄在清理時被改名，gate 的輸出與結束碼仍與不帶旗標時相同，gate 檔也寫進那個答案；搬移失敗的三個案例在搬移前一刻把舊答案放回名稱上，並檢查移除或清空發生在失敗的搬移之後、寫入失敗的警告本身說舊答案可能還在。

## Non-Goals

- 第 3–6、8–10、12–16 列（另開 follow-up，或交給 #622／#618）。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：同一個 requirement。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
