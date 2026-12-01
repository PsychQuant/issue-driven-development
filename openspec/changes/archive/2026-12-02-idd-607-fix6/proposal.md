**GitHub-side tracker**: #607（verify 第 6 輪的修正）

## Why

#607 第 6 輪 verify 找到兩個測試缺口（站在 PARTIALLY 列後面）：沒有直接驗證 gate 寫進最新結果的 coverage 與 reviewers 兩行（全寫成完整也測不出來）；重讀同一份報告時計數改變、原輪次計數不變，沒有測試。

## What Changes

- 測試：報告從 `1 / 2`、`4 / 5` 改成 `1 / 1`、`6 / 6` 再讀，最新結果先記為不完整、再記為完整，第 1 輪仍是不完整；同一份報告改成 Blocking 再讀，仍是一輪，gate 讀到 1 個 Blocking，第 1 輪仍是 0 個 Blocking、1 個 In-scope fix。
- 規格 `idd-pr-hitl-modes`：Example 的表格多兩列。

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
