**GitHub-side tracker**: #607（verify 第 4 輪的修正）

## Why

#607 第 4 輪 verify 找到：gate 用新的一次讀取取代「最新的 gate 結果」時，舊的那一份（例如 #607 之前的 gate 寫的、沒有這兩行的）已被 `next` 當作不完整的 coverage，換輪時這個判斷遺失，`early` 會把 2 → 1 誤算成 1 → 1 而答合併（HIGH）。另外：reviewers 重讀的測試沒有確認後來發現的不完整留在輪次紀錄裡；規格把 `next` 的依據寫成封閉的清單，漏了會改變答案的執行狀態。

## What Changes

- `close-stage.py`：取代最新的 gate 結果之前，把它沒有完整的那一行（沒有帶這個值也算）併進它那一輪的紀錄，跟重讀時一樣；讀不出來的結果不併（`next` 在那裡已經停下）。
- 規格：同上；`next` 的依據改寫成不封閉的說法，並點名先前的 `fix` 答案、`--review`、`--in-chain`；Example 的表格多兩列。
- 測試：reviewers 重讀之後，第 2 輪取代最新結果時第 1 輪仍記為不完整；最新結果由舊版 gate 寫（沒有這兩行）時，第 1 輪算 2、第 2 輪算 1，都答 fix。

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
