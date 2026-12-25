## 1. 程式

- [x] 1.1 Example「one read that fails among several issues」：單張的讀取失敗不影響其他張；驗證：`check-existing-work` suite 8b，舊程式有 3 項失敗
- [x] 1.2 Example「a list of the code repository that is cut」：沒讀完的清單逐張看；驗證：`check-existing-work` suite 的程式 repo 一段
- [x] 1.3 Example「the calls of the existing-work check」：先單獨問第一張，再一次問完其餘的，交出之前再問一次，被中斷時保留；驗證：`rest-queue` suite 的 block `many-candidates-with-existing-work`，舊程式有 9 項失敗
- [x] 1.4 同一個 Example 裡「有一次讀取失敗」的幾列：`resume` 與讀不到 reopen 紀錄的 E3 輪到時單獨再問；驗證：同一個 block，改之前 4 項失敗

## 2. 收尾

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4] `idd-all` 的 SKILL.md、`references/pr-issue-matching.md`、程式開頭的說明與 `CHANGELOG.md` 一致；驗證：改到的 suite 0 失敗
