**GitHub-side tracker**: #623（verify 第 10 輪的修正）

## Why

#623 第 10 輪 verify 找到：fix9 的規格說檢查之後才出現在名稱上的連結會被最後的搬移取代、不會寫穿，但沒有測試；狀態目錄被換成連結的情況沒有斷言 `append` 以 0 結束；`append` 讀 gate 檔時 `fstat` 失敗會漏關描述符（LOW）。

## What Changes

- `stop-mode-log.py`：`fstat` 失敗時先關描述符再往外拋。
- 規格 `idd-pr-hitl-modes`：gate 寫檔的 Example 加上「檢查之後才出現的連結」；新增「讀不到型別的 gate 檔不會一直開著」的 Example。
- 測試：檢查一做完就在名稱上放連結，確認名稱變成 0600 的一般檔、內容是這一輪的答案、連結指到的檔不變、沒有留下暫存檔；目錄被換成連結時 `append` 以 0 結束；`fstat` 失敗時，開啟 gate 檔之後有關掉同一個描述符（照開關的先後比對，描述符號碼會重用）。

## Non-Goals

- 第 3–6、8–10、12–16 列（另開 follow-up，或交給 #622／#618）。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：同一個 requirement。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code: plugins/issue-driven-dev/scripts/stop-mode-log.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/stop-mode-log/test.sh
