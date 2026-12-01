**GitHub-side tracker**: #623（verify 第 8 輪的修正）

## Why

#623 第 8 輪 verify 找到：裝置與 inode 的比對只保護清空；名稱在 `lstat` 之後被換掉、而 `unlink` 成功時，換進來的檔案會被刪掉，規格卻寫成會保留它並警告；讀取的測試只確認 `dir_fd` 是整數，沒有確認它就是 `open_state_dir` 回傳的那一個，也沒有斷言寫入了紀錄。

## What Changes

- 規格 `idd-pr-hitl-modes`：寫明移除是照名稱的：那一刻在那個名稱上的檔案會被移除，那是狀態目錄裡的一個項目，不會動到別的路徑的內容；清空會改到檔案本身（每個連結共用），所以才要先比對裝置與 inode。Example 加上移除成功前換進來的檔案（連到狀態目錄外的路徑）。
- `close-stage.py`：`clear_old_gate_answer` 的說明寫明這一點，行為不變。
- 測試：移除成功前換進一個連到外面的檔案，名稱消失、外面的路徑內容不變；讀取的測試確認開檔用的就是 `open_state_dir` 回傳的描述符，並斷言紀錄寫入。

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
