## 1. 測試

- [x] 1.1 Example「which changed path asks for the sake of CODEOWNERS」與「a push to an open pull request」：新的 `codeowners` suite；驗證：改動之前失敗
- [x] 1.2 Example「a pull request that waits for a review」與「what a person's agreement about CODEOWNERS answers」：`close-stage` suite
- [x] 1.3 Example「what start says of a CODEOWNERS file」與接手 open PR 的列：`rest-queue` suite

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「Whether an owner named in CODEOWNERS would be asked is decided in one place」：`scripts/lib/codeowners.py` 與 `close-stage.py` 的三個呼叫端、兩個 push；驗證：`codeowners` suite
- [x] 2.2 [after: 1.2] requirement「An automatic merge does not pass by a review that was asked for」：`scripts/lib/intent.py`；驗證：`close-stage` suite
- [x] 2.3 [after: 1.3] requirement「A person's agreement that owners are asked is recorded for one rest run」：`rest-queue.py start`、`reststate.py`、`idd-all/SKILL.md`；驗證：`rest-queue` suite
