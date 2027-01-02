## 1. 測試

- [x] 1.1 Example「the setting of the main folder counts in a folder made from it」：`attach-upload` suite 的 n1 到 n16；驗證：改之前該留在本機的檔案都被上傳
- [x] 1.2 Example「where the block goes in the body」：同一個 suite 的 o1 到 o7；驗證：改之前表格在 Current Status 下面，下一次更新之後消失
- [x] 1.3 Example「when cleanup removes the clone」新增的一列：`idd-clone-cleanup` suite；驗證：改之前 clone 被刪掉
- [x] 1.4 Example「what idd-all passes to idd-issue」：`attachment-retention` suite 的 h15b、h15c

## 2. 實作

- [x] 2.1 [after: 1.1] `lib/workdirs.py` 的 `made_from` 回答一個資料夾從哪個主資料夾建出來；`attach-upload.py` 用它讀主資料夾的設定
- [x] 2.2 [after: 1.2] `lib/current_status_splice.py` 的 `add_above`；`attach-upload.py` 用它放表格與清單
- [x] 2.3 [after: 1.3] `idd-clone.py` 的 `attachments_below`，用在保留的原因與刪除前的第二次檢查
- [x] 2.4 [after: 1.4] `/idd-all` Phase 1 的說明；兩份 reference 與 `rules/process-attachments.md` 一致
