## 1. 測試

- [x] 1.1 Example「a check that cannot be stopped」：`no-signal.py` 讓送給 process group 的訊號失敗或沒有作用，閘門要在上限之內以 2 結束並說明；停得掉與自己結束的檢查沒有這句話；驗證：改動之前閘門等滿 60 秒，沒有說明

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「Exit codes report the result」：`run_group` 最後的等待加上上限與 stderr 的說明；驗證：`idd-ci-gate` suite 0 失敗
- [x] 2.2 [after: 2.1] `idd-all` Phase 4.5 與 `config-protocol.md` 寫明這種情況，`CHANGELOG.md` 列出 change；驗證：`ci-gate-stopped` suite 0 失敗
