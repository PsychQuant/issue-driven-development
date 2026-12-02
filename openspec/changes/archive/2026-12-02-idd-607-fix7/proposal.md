**GitHub-side tracker**: #607（verify 第 7 輪的修正）

## Why

#607 第 7 輪 verify 找到兩個測試缺口（站在 PARTIALLY 列後面）：重讀時計數改變的測試沒有驗證原輪次的 LOW 計數；舊版 gate 的最新結果缺兩行時，只驗證了 coverage 那一行留在第 1 輪，沒有驗證 reviewers 那一行。

## What Changes

- 測試：重讀後 gate 讀到 0 個 LOW、第 1 輪仍是 1 個；舊版 gate 的情況裡第 1 輪的 reviewers 也記為不完整。
- 規格 `idd-pr-hitl-modes`：Example 表格的兩列跟著改。

## Non-Goals

- #598（等 #607 合併）。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：停止模式的 requirement。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
