**GitHub-side tracker**: #607（verify 第 10 輪的修正）

## Why

#607 第 10 輪 verify 找到兩個測試缺口（站在 PARTIALLY 列後面）：兩行結果不同（coverage 完整、reviewers `4 / 5`）時，沒有直接驗證兩份紀錄各自存對；舊輪次缺欄、最新讀取卻記為完整的情況沒有隔離測試。

## What Changes

- 測試：coverage 完整、reviewers `4 / 5` 的報告讀過後，最新結果與第 1 輪都記為完整、不完整；輪次缺 coverage（或 reviewers）欄、最新讀取記為完整時，仍算不完整（fix；停下不合併）。
- 規格 `idd-pr-hitl-modes`：三個 Example 表格各多一列。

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
