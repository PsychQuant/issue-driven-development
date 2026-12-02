**GitHub-side tracker**: #607（verify 第 5 輪的修正）

## Why

#607 第 5 輪 verify（改走 OpenAI API）找到：同一份報告重讀成 `unparseable` 時，重讀的分支仍會回寫，把兩行都永久記為不完整；之後報告恢復正常，`next` 仍把覆蓋率當成 Blocking（HIGH）。

## What Changes

- `close-stage.py`：重讀只在讀得出來時回寫；`unparseable` 的讀取只成為最新的 gate 結果（`next` 在那裡停下），不改輪次紀錄。
- 規格：同上；Example 的表格多一列。
- 測試：完整的 PASS 報告、改成 `1 / 2`（對 PASS 而言讀不出來）再讀、改回來再讀：中間不合併、第 1 輪兩行仍是完整，最後再次合併。

## Non-Goals

- #598（等 #607 合併）。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：停止模式的 requirement。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
