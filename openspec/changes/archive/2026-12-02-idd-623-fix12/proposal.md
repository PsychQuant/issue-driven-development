**GitHub-side tracker**: #623（verify 第 12 輪的修正）

## Why

#623 第 12 輪 verify 找到兩個測試缺口（站在 PARTIALLY 列後面）：寫入的記錄只看 `os.replace` 的第一個引數（來源），目的端改成絕對路徑也測不出來；Phase 4 的負向檢查只排除 `"$CWD/...` 這一種重導向寫法。

## What Changes

- 測試：記錄每一步收到的所有名稱（搬移的兩端）與目錄描述符，都要是狀態目錄裡的相對名稱；Phase 4 的 gate 區塊裡，除了註解，沒有指令提到 gate 檔，重導向只能到描述符或 `/dev/null`，也沒有 `tee`。
- 規格 `idd-pr-hitl-modes`：兩個 Example 的說法跟著改。

## Non-Goals

- 第 3–6、8–10、12–16 列（另開 follow-up，或交給 #622／#618）。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：同一個 requirement。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/stop-mode-log/test.sh
