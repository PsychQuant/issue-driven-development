## 1. 測試

- [x] 1.1 Example「what the list of checks hides when nothing on it failed」：`close-stage` suite 的 `behind-*`、`shown-*`；驗證：改動之前該停的每一列都是 `merged`
- [x] 1.2 Example「which later check run of an app clears an earlier one」：`close-stage` suite 的 `app-*`；驗證：改動之前該停的每一列都是 `merged`
- [x] 1.3 Example「what the close stage does without the list of the check runs」：`close-stage` suite 的 `blind-*` 與 `behind-local-mode`；驗證：改動之前失敗
- [x] 1.4 Example「when the time without a change begins again」：`close-stage` suite 的 `behind-grace`；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.3] requirement「A check is judged by every check run of its name」：`close-stage.py` 的 `sort_failed` 與 `ghread.py` 的 `earlier_failures`；驗證：`close-stage` suite，#888 的表格不變
- [x] 2.2 [after: 1.2] 同一條 requirement 裡其他 App 的 check run：`ghread.py` 的 `not_cleared`；驗證：`close-stage` suite
- [x] 2.3 [after: 1.4] 隱藏的 job 結束之後重新算等待的時間：`close-stage.py` 的 `wait_for_checks`；驗證：`close-stage` suite
- [x] 2.4 `close-stage-rerun.md`、`config-protocol.md`、`idd-all` 的 SKILL.md、`CHANGELOG.md`；驗證：內容審查，與 requirement 一致
