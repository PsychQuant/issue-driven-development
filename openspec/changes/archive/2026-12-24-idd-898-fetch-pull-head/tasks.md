## 1. 測試

- [x] 1.1 Example「a head commit the clone does not have」：`close-merge-lookup` 在沒有做過 branch 的 clone 照原文執行 Step 1.55；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] Step 1.55 在檢查之前取 `refs/pull/<N>/head`；驗證：1.1 通過

## 3. 收尾

- [x] 3.1 [after: 2.1] `check-merge-completeness.sh` 開頭的說明與 `CHANGELOG.md`；驗證：改到的檔案所屬的 suite 沒有新的失敗
