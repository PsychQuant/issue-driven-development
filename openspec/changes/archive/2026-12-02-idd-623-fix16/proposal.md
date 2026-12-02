**GitHub-side tracker**: #623（verify 第 16 輪的修正）

## Why

#623 第 16 輪 verify 找到兩項（都站在 PARTIALLY 列後面）：搬移後名稱上的連結（或目錄）系統拒絕移除時，警告沒說留下了什麼、為什麼，目錄的分支也把任何失敗都說成「有東西」；Phase 4 的測試以字串片段比對呼叫，`yes-extra` 也會通過，帶引號的 `tee` 路徑也漏掉。

## What Changes

- `close-stage.py`：系統拒絕移除的項目（連結、目錄）留在原處，警告寫出它是什麼、原因，並說舊答案可能還在；一般檔照舊在檢查後清空。
- 規格 `idd-pr-hitl-modes`：同上；兩個 Example 的說法跟著改。
- 測試：連結刪不掉時留下並在警告中說明原因；有東西的目錄的警告寫出原因；Phase 4 的呼叫以 shell 字詞比對完整參數；`tee` 不論名稱或路徑、加不加引號都算寫檔。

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
