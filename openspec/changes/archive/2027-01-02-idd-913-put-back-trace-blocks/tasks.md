## 1. 測試

- [x] 1.1 Example「which trace blocks come back after the archive」：`spec-stage` 對每一列跑 `archive-settle` 兩次；驗證：該放回區塊的每一列在改動之前的程式上失敗
- [x] 1.2 `spec-change-parity` 加案例 `archive-settle-traces`，兩版的輸出與留下的檔案都比

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/spec-change.py`：`trace_blocks`、`put_traces`、`settle_traces`，輸出加 `trace_written`，檔頭的說明跟著寫；驗證：`spec-stage`、`spec-change-answers` 0 失敗
- [x] 2.2 [after: 1.2, 2.1] `swift/Sources/IDDSpecChange/ArchiveSettle.swift` 做同樣的改動；驗證：`IDD_TEST_BIN` 指到編好的執行檔，`spec-stage` 0 失敗，`archive-settle-traces` 兩版相同
- [x] 2.3 [after: 2.1] `references/spec-wrapper.md` 第 5 步說明新欄位，`references/working-tree-writers.md` 的那一列，`CHANGELOG.md` 一筆；驗證：`spec-stage` 檢查契約提到 `trace_written`
