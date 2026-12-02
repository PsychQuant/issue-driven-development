**GitHub-side tracker**: #607（verify 第 9 輪的修正）

## Why

#607 第 9 輪 verify 找到兩個測試缺口（站在 PARTIALLY 列後面）：第一次讀到兩行不完整後，沒有直接驗證第 1 輪的兩個欄位（之後的重讀會掩蓋第一次寫錯）；重讀加上 Rejected 的測試沒有驗證 `last_gate` 存的是數量 1。

## What Changes

- 測試：第一次讀取後，第 1 輪的兩行也是不完整；`last_gate` 的 Rejected 是數字 1。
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
