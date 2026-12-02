**GitHub-side tracker**: #623（verify 第 18 輪的修正）

## Why

#623 第 18 輪 verify 找到兩項（都站在 PARTIALLY 列後面）：搬移後的一般檔第一次移除失敗時，清除舊答案的函式在清空前又依名稱移除一次，名稱在兩次之間換成可移除的檔案時會刪掉它；Phase 4 的測試只認得重導向與 `tee`，區塊加一行 `cp` 也不會失敗。

## What Changes

- `close-stage.py`：第一次移除失敗時，呼叫端把看到的檔案與失敗原因交給清除函式，函式直接比對身分後清空，不再依名稱移除。
- 規格 `idd-pr-hitl-modes`：同上；Phase 4 的 Example 加上執行的檢查。
- 測試：名稱第二次可以移除時，中間換進來的檔案仍留著，警告寫出第一次移除失敗的原因；Phase 4 區塊在只有 `gh`、`git`、`jq`、`python3` 四個替身的 PATH 上實際執行，檢查呼叫的命令與順序，並確認沒有留下檔案。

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
