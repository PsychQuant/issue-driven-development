## 1. 測試

- [x] 1.1 Example「the close stage of an issue in flight for 25 hours」：`close-stage/scenarios.sh` 的三列；驗證：前兩列在改動前失敗
- [x] 1.2 Example「the review flag of a rest run has one reader」與「a session that was taken over writes nothing, whatever became of the run」改過的幾列：`rest-queue/test.sh`；驗證：在改動前失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「A rest run keeps its review flag」：`by_record` 改用 `reststate.run_at`；requirement「The commands of one rest run do not overlap」的例外拿掉

## 3. 收尾

- [x] 3.1 [after: 2.1] `CHANGELOG.md` 列出 change
