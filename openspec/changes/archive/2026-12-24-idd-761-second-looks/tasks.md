## 1. 測試

- [x] 1.1 Example「the result changes while a command waits for the lock of the issue」：`close-stage/scenarios.sh` 的三列；驗證：三列在改動前都失敗
- [x] 1.2 Example「the diagnosis says whether the premise of the issue still holds」新增的一列，與八種寫法的對照：`rest-queue/test.sh`；驗證：在改動前失敗
- [x] 1.3 Example「a state folder that cannot be looked at is not a run that ended」多測只有 `state` 資料夾沒有權限：`rest-queue/test.sh`；驗證：以非 root 帳號執行

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「reset, init and delete-branch act on the result as it is under the lock of the issue」：`reset`、`init` 與 `delete-branch`
- [x] 2.2 [after: 1.2] requirement「The Diagnosis says whether the premise of the issue still holds」：`intent.premise` 略過 HTML 註解

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2] `CHANGELOG.md` 列出 change
