**GitHub-side tracker**: #607（verify 第 11 輪的修正）

## Why

#607 第 11 輪 verify 找到兩個測試缺口（站在 PARTIALLY 列後面）：舊版 gate 寫的最新結果被同一份報告的重讀取代時，第 1 輪的不完整是否保留，沒有測試；reviewers 跨輪的測試沒確認第二輪真的寫入。

## What Changes

- 測試：讀過一次的報告，把最新結果改寫成舊版 gate 的樣子，再重讀同一份報告：仍是一輪、第 1 輪兩行都是不完整、`next` 不合併；reviewers 跨輪的測試確認第二輪已記下，最新結果是它的報告。
- 規格 `idd-pr-hitl-modes`：Example 表格的一列跟著改，另多一列。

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
