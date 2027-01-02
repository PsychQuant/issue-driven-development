## 1. 測試

- [x] 1.1 Example「which edits of a requirement the link check reads as a change」：`spec-stage` 對每一列跑 `links`；驗證：除了內文也有改的那一列，其餘五項檢查在改動之前的兩版程式上都失敗
- [x] 1.2 `spec-change-parity` 加案例 `links-only-trace`；驗證：只改 Python 版時這個案例不同

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/spec-change.py` 的 `cmd_links` 比對前兩邊都過 `plain_text`，檔頭的說明跟著寫；驗證：`spec-stage`、`spec-change-answers`、`spec-change` 0 失敗
- [x] 2.2 [after: 1.2] `swift/Sources/IDDSpecChange/Links.swift` 做同樣的改動，用 `Delta.compared`；驗證：`IDD_TEST_BIN` 指到編好的執行檔，`spec-stage` 0 失敗，`links-only-trace` 兩版相同
- [x] 2.3 `CHANGELOG.md` 一筆
