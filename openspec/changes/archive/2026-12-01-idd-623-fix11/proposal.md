**GitHub-side tracker**: #623（verify 第 11 輪的修正）

## Why

#623 第 11 輪 verify（改走 OpenAI API）找到：最後的搬移依名稱找暫存檔，關檔之後若有人把暫存檔換掉，gate 會發布換進來的檔、不警告（MEDIUM，站在 PARTIALLY 列後面）；測試沒有驗證寫入的每一步都在受防護的目錄裡用相對名稱；「舊答案的狀態讀不到」與「目錄打開了卻進不去」兩個規格要求的警告沒有測試。

## What Changes

- `close-stage.py`：搬移之後確認名稱上的項目就是剛寫的檔（device 與 inode 相同），不是就當成寫入失敗（警告、移除那個項目）。
- 規格 `idd-pr-hitl-modes`：同上，並寫明信任到哪裡為止：能寫狀態目錄的程序在檢查之後仍能改答案，就像它能直接寫答案檔一樣；gate 寫檔的 Example 加四種情況。
- 測試：搬移前在暫存名稱上換一個檔；記錄寫入的每一步（相對名稱、在狀態目錄裡執行）；搬移失敗且舊答案的狀態讀不到；狀態目錄進不去。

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
