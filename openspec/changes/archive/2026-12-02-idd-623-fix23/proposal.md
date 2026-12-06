**GitHub-side tracker**: #623（verify 第 23 輪的修正）

## Why

#623 第 23 輪 verify 找到四項，都站在 PARTIALLY 列後面：關閉狀態目錄描述符時若回報錯誤，例外會離開 helper，gate 在讀報告前或印出答案前中止；規格說最後的搬移會取代名稱上的任何項目，但目錄取代不了；「不切換工作目錄」的檢查只在失敗替身裡，直接以指令執行的案例（被拒的參數、重複的旗標、umask）沒有；`append` 沒有缺 `O_DIRECTORY` 與做不到相對於已開啟目錄的操作這兩個案例。

## What Changes

- `close-stage.py`：關閉狀態目錄描述符失敗只警告（`close_dir`）。
- 規格 `idd-pr-hitl-modes`：最後的搬移取代的是系統允許檔案取代的項目（一般檔、檢查後才放上的連結）；名稱上是目錄時寫入失敗並警告，目錄留著。Example 跟著改。
- 測試：關閉失敗的案例；名稱上是目錄的案例；這個 Example 的每一次 gate 執行（以指令執行的也算）都經過一個拒絕切換工作目錄的替身，逐次記錄，最後檢查沒有任何一次切換、且次數相符；`append` 補上兩個平台案例。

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
