## 1. 程式

- [x] 1.1 Example「the merged list is read down to the issue」：讀到早於最早那張 issue 的 PR 才停，讀不到的那一頁不蓋掉前面的；驗證：`check-existing-work` suite 7b，舊程式有 11 項失敗
- [x] 1.2 Example「the merged list at its limit is bounded by the issue's creation time」：上限改為 1000 筆，原因寫出讀到哪一天；驗證：同上
- [x] 1.3 Example「a list that was cut and one that could not be read」：`--pr-limit 100` 與沒有帶的兩種答案；驗證：`check-existing-work` suite 7c

## 2. 收尾

- [x] 2.1 [after: 1.1, 1.2, 1.3] `references/pr-issue-matching.md`、程式開頭的說明、requirement「A failed lookup or a truncated list SHALL be reported as unknown, never as clear」與 `CHANGELOG.md` 一致；驗證：改到的 suite 0 失敗
