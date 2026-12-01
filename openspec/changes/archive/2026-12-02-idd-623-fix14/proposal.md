**GitHub-side tracker**: #623（verify 第 14 輪的修正）

## Why

#623 第 14 輪 verify 找到三項（都站在 PARTIALLY 列後面）：搬移後名稱上的若是目錄，`unlink` 移除不了、清除舊答案也會略過它，之後的 gate 無法寫入；Phase 4 的測試沒有把旗標綁在實際產生 `GATE_JSON` 的指令上（行尾註解裡的旗標也算），`>&word` 又被當成描述符；`append` 的測試沒有驗證所給目錄只查一次。

## What Changes

- `close-stage.py`：搬移後名稱上的不是自己寫的項目，是空目錄就移除；有東西的目錄留下，警告說明舊答案可能還在。
- 規格 `idd-pr-hitl-modes`：同上；三個 Example 的說法跟著改。
- 測試：暫存名稱被換成空目錄與有檔案的目錄；Phase 4 只看設定 `GATE_JSON` 的那一個指令（接起續行、去掉 ` #` 之後的註解），`>&word` 除了描述符與 `-` 都算寫檔；所給目錄第二次查詢會回答別的目錄時，`append` 只查一次並照常寫紀錄。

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
