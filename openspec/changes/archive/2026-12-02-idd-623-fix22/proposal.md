**GitHub-side tracker**: #623（verify 第 22 輪的修正）

## Why

#623 第 22 輪 verify 找到三項。兩項站在 PARTIALLY 列後面：平台沒有 `O_NOFOLLOW`、`O_DIRECTORY` 或 `O_NONBLOCK` 時，程式把缺的旗標當成 0 繼續讀寫，連結會被跟隨、FIFO 會被等待；「檢查之後才放上連結」的測試只證明連結曾被放上，沒有證明搬移當下還在。第三項是測試缺口：中斷的案例接受任何非零結束碼，gate 若試著切換工作目錄而被測試替身擋下，也會被算成預期的中斷。

## What Changes

- `close-stage.py`：`open_state_dir` 在平台缺這三個旗標之一時拒絕（與做不到相對於已開啟目錄的操作時相同）：gate 不寫也不移除，只警告。之後的開啟直接用這些旗標。
- `stop-mode-log.py`：`append` 經 `open_state_dir` 拿到同一個拒絕，說狀態目錄不能用，不寫紀錄。
- 規格 `idd-pr-hitl-modes`：同上；Example 跟著改。
- 測試：三個缺旗標的平台（gate）與兩個（`append`）；連結的案例在搬移的那一刻記下名稱上是什麼；gate 以例外結束時也檢查工作目錄，中斷的案例要以它自己丟出的中斷結束（結束碼 130）。

## Non-Goals

- 第 3–6、8–10、12–16 列（另開 follow-up，或交給 #622／#618）。
- 這次沒有動的兩個開啟（run state 的鎖檔、stop-mode 紀錄檔）是 #602、#603 的程式，不在這張 issue 的範圍。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：同一個 requirement。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/stop-mode-log.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/stop-mode-log/test.sh
