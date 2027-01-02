## 1. 程式

- [x] 1.1 Example「the merged list is read down to the issue」：讀到早於最早那張 issue 的 PR 才停，讀不到的那一頁不蓋掉前面的；驗證：`check-existing-work` suite 7b，舊程式有 11 項失敗
- [x] 1.2 Example「the merged list at its limit is bounded by the issue's creation time」：上限改為 1000 筆已合併的與 30 頁，原因寫出讀到哪一天；驗證：同上
- [x] 1.3 Example「a list that was cut and one that could not be read」：`--pr-limit 100` 與沒有帶的兩種答案；驗證：`check-existing-work` suite 7c
- [x] 1.4 Example「what is read when rows leave the list」：每一頁與前一頁重疊，接不上就退回去再讀；驗證：`check-existing-work` suite 7b 與程式 repo 一段，改之前 6 項失敗
- [x] 1.5 Example「a later page that cannot be read」：逐張的 `merged_unread`；驗證：`idd-list-merged-work` suite，改之前 1 項失敗
- [x] 1.6 Scenario「More open pull requests than one page holds」與 Example「the limit and one below it」：open 的清單讀到 1000 筆；到了上限 `start` 不開始新的 run；驗證：`check-existing-work` suite 7 與 `rest-queue` 的 `the-open-pull-requests`

## 2. 收尾

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6] `references/pr-issue-matching.md`、程式開頭的說明、requirement「A failed lookup or a truncated list SHALL be reported as unknown, never as clear」與 `CHANGELOG.md` 一致；驗證：改到的 suite 0 失敗
