**GitHub-side tracker**: #623（verify 第 21 輪的修正）

## Why

#623 第 21 輪 verify 找到兩項（都站在 PARTIALLY 列後面）：在開不了目錄描述符的平台上，gate 清除舊答案後是照路徑回到原本的工作目錄，這個目錄期間被改名就回不去（或回到占用了原路徑的另一個目錄），gate 仍繼續判定，相對的 `--cwd` 會解析到別處；改名的測試只把目錄設成不可列出，沒有確認真的讀不了，也沒有依平台分開。

第 3、20、21 輪找到的是同一件事的三個樣子：gate 為了讓檔案操作相對於狀態目錄而切換工作目錄，之後要回去。這次不再補「怎麼回去」，改成不切換。

## What Changes

- `close-stage.py`：gate 答案檔的每一步（建立暫存檔、搬移、檢查、移除、清空）都把已開啟的狀態目錄描述符當 `dir_fd` 傳進去，檔名不帶目錄；`inside()` 拿掉，gate 不再改變工作目錄。平台做不到相對於已開啟目錄的操作時，不寫也不移除，只警告。
- 規格 `idd-pr-hitl-modes`：同上；Example 跟著改。
- 測試：測試替身對每個案例都拒絕 `chdir`／`fchdir`，並檢查 gate 結束時仍在開始的目錄，違反就算該案例失敗；記錄的每一步都要拿到狀態目錄的描述符（搬移的兩端各一個），且 gate 不在狀態目錄裡；改名的案例不再靠目錄權限；「檢查之後才放上連結」的案例確認連結在搬移時確實在。

## Non-Goals

- 第 3–6、8–10、12–16 列（另開 follow-up，或交給 #622／#618）。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：同一個 requirement。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
