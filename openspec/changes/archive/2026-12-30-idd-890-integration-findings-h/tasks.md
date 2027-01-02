## 1. 測試

- [x] 1.1 Example「which stop names the way to merge without the seat」新增的四列：`close-stage` suite；驗證：改動之前五項失敗
- [x] 1.2 Example「GitHub does not answer about a check」新增的兩列：`close-stage` suite；驗證：改動之前失敗
- [x] 1.3 Example「a comment deleted before the run began」與「timeline answers and the result」改到的列：`close-stage` suite；驗證：改動之前合併了

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A decision can merge a round without the cross-model seat」：`seat_way`；驗證：`close-stage` suite
- [x] 2.2 [after: 1.2] requirement「A remote check that never started is not a failed check」：`why_unread`、`refused` 與 `sort_failed`；驗證：`close-stage` suite
- [x] 2.3 [after: 1.3] requirement「The close stage stops when someone else became involved」與「Open pull requests are handled before the issues」：`first_diagnosis`、`issue_meta` 與 `check_others`；驗證：`close-stage` suite
