## 1. 測試

- [x] 1.1 Example「a call that cannot be ended」：`probe-end.py` 把訊號之後各次等待的上限與 `sleep` 加總，超過五秒就失敗，`rounds.sh` 與 `scenarios.sh` 都經過它；驗證：連等兩次、等完再睡 20 秒、上限 30 秒的版本都失敗
- [x] 1.2 Example「the three answers of the probe」新增的一列：呼叫寫出答案、資料夾清不掉；驗證：改回 `TemporaryDirectory` 的版本丟出 `OSError`

## 2. 收尾

- [x] 2.1 [after: 1.1, 1.2] requirement「The cross-model seat is probed before a round is spent」寫明兩點，`CHANGELOG.md` 列出 change；驗證：`spectra validate` 通過，改到的 suite 0 失敗
