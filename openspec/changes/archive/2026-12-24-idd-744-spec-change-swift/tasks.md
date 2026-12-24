## 1. 共用的部分

- [x] 1.1 「What the programs need from Python's library gives the same results」：文字、JSON、路徑照 Python 3.12；驗證：`swift test` 逐列比對 `python-library.json`，`idd-binary-release` 重新產生這份表
- [x] 1.2 「Another program is run to its end or to its limit」：輸出大於管線容量不會卡住，stdin 是空的，逾時停掉它啟動的行程；驗證：`swift test` 的 `CommandTests`
- [x] 1.3 「A file is replaced in one step」；驗證：`swift test` 的 `FilesTests`

## 2. spec-change

- [x] 2.1 [after: 1.3] 「idd spec-change does what spec-change.py does」：14 個子指令；驗證：下面 3.1 的 suite 與 3.2 的案例
- [x] 2.2 [after: 2.1] 「Every pattern of a moved program is in the table」；驗證：`swift test` 的 `PatternTests`

## 3. 兩版的比對

- [x] 3.1 [after: 2.1] 「The suites of a moved program run for both versions」：`IDD_TEST_BIN` 與 `run-all-tests.sh`；驗證：`scripts/tests/version-under-test/test.sh`、`scripts/tests/run-all-tests-self/test.sh`，bash 5 與 bash 3.2
- [x] 3.2 [after: 2.1] 「Every subcommand of a moved program is compared」；驗證：`scripts/tests/spec-change-parity/test.sh` 對兩版都通過
- [x] 3.3 [after: 3.1] CI 多一個對 Swift 版跑 suite 的工作，README 與 CHANGELOG 說明；驗證：內容審閱
