**GitHub-side tracker**: #623（verify 第 19 輪的修正）

## Why

#623 第 19 輪 verify 找到兩項（都站在 PARTIALLY 列後面）：gate 在寫入前就結束（被中斷、被終止）時，上一輪的答案還在，下一個區塊可能拿它當這一輪的；Phase 4 的執行測試只攔得到依名稱找的命令，以絕對路徑呼叫的命令不經過替身，`find -type f` 也看不到連結與 FIFO。

## What Changes

- `close-stage.py`：gate 接受參數且帶 `--write-answer yes` 時，讀報告之前先移除或清空上一輪的答案（與寫入失敗後的處理相同）。程序沒有走到這一步（無法啟動、讀參數時就結束）的情況不在此列，規格寫明。
- 規格 `idd-pr-hitl-modes`：同上；兩個 Example 跟著改。
- 測試：gate 在寫入前被中斷時，舊答案已不在；Phase 4 區塊經 bash 的 `DEBUG` trap（含 command substitution）記錄每個執行的命令，第一個字（去掉開頭的變數指派）只能是 `gh`、`git`、`jq`、`python3` 或 `case`、`[`、`echo`、`exit`；工作目錄與 home 在執行前後逐項比對，不分種類；「state 目錄進不去」的 harness 改成清除與寫入兩步都進不去。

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
