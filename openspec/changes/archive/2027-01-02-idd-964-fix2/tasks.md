## 1. 測試

- [x] 1.1 Example「which values stop the call」改到的兩列：`idd-route-blocks` suite 執行 Step 3.7 的區塊；驗證：`actionability.sh` 讀不到的那一項在修正之前失敗
- [x] 1.2 Example「which answers get the section」「what the user reads before the answer」新增的列，以及錯誤結束、`allowed-tools` 與統計表名稱的句子：`idd-route-blocks` suite 讀三個 skill；驗證：修正之前的 skill 上失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「The blocks that call idd-route run as written against the pinned version」：`idd-diagnose` Step 3.7 的區塊與 `idd-route-stats` 的鐵律；驗證：`idd-route-blocks` 0 失敗
- [x] 2.2 [after: 1.2] requirement「Step 3.7 shows the answer and the exit code of the binary」：`idd-diagnose` Step 3.7 的清單；驗證：`idd-route-blocks` 0 失敗
- [x] 2.3 [after: 1.2] requirement「A backfill shows its counts before it writes」：`idd-route-backfill` 的步驟與 `allowed-tools`；驗證：`idd-route-blocks` 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.3] 兩份 CHANGELOG
