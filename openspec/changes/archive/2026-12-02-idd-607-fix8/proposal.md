**GitHub-side tracker**: #607（verify 第 8 輪的修正）

## Why

#607 第 8 輪 verify 找到：最新的 gate 結果保存了重讀時的兩行，卻沒保存重讀時的 Rejected 計數；同一份報告重讀時新增了 Rejected finding、coverage 又變成不完整，`next` 會把缺口算成一個 Blocking 而答 fix，違反「最新結果含 Rejected 時停下、不合併」（HIGH）。另外，連續三份 0 Blocking、coverage 不完整的報告沒有測試。

## What Changes

- `close-stage.py`：最新的 gate 結果也記下該次讀取的 Rejected 計數。
- `lib/stopmode.py`：輪次或同一份報告最新一次讀取有 Rejected finding 時，停下、不合併。
- 規格：寫明重讀找到的 Rejected 也算；Example 表格多兩列。
- 測試：同一份報告重讀時加上 Rejected finding（coverage 也改成 `1 / 2`）：停下、不合併；連續三份 0 Blocking、`1 / 2` 的報告：fix、fix，然後以 `(1 → 1 → 1)` 停下、不合併。

## Non-Goals

- #598（等 #607 合併）。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：停止模式的 requirement。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/lib/stopmode.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
