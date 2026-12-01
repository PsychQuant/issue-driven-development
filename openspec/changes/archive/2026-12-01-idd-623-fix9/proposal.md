**GitHub-side tracker**: #623（verify 第 9 輪的修正）

## Why

#623 第 9 輪 verify 找到：`append` 第二次驗證狀態目錄（在 `open_state_dir` 裡）丟出的 `Stop` 沒有被接住，會以 traceback 結束；規格寫目的名稱上的連結一律拒絕，但檢查之後才出現的連結會被最後的 rename 取代（不會寫穿連結）；測試沒有驗證狀態目錄逐層、不跟著連結開啟。

## What Changes

- `stop-mode-log.py`：用同一個 close-stage 實例，受防護的開啟失敗（`Stop` 或 `OSError`）一律回報狀態目錄不能用。
- 規格 `idd-pr-hitl-modes`：檢查時就在名稱上的連結會被拒絕；最後的搬移取代那時名稱上的項目，不寫穿連結；新增一個 Example。
- 測試：逐層開啟、每層相對於上一層並帶 `O_NOFOLLOW`；檢查後把一層換成連結；`open_state_dir` 丟出 `Stop`。

## Non-Goals

- 第 3–6、8–10、12–16 列（另開 follow-up，或交給 #622／#618）。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：同一個 requirement。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code: plugins/issue-driven-dev/scripts/stop-mode-log.py, plugins/issue-driven-dev/scripts/tests/stop-mode-log/test.sh
