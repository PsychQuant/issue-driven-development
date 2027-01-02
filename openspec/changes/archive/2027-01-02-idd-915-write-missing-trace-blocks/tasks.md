## 1. 測試

- [x] 1.1 Example「which requirements get a trace block of the change」：`spec-stage` 對每一列跑 `archive-settle`；驗證：該寫區塊、該列進 `trace_missing` 的每一列在改動之前的程式上失敗
- [x] 1.2 Example「the files a trace block keeps」加一列，說明後來刪掉的檔不列進去；驗證：在改動之前的程式上失敗
- [x] 1.3 兩個假設 `archive-settle` 不會加區塊的舊檢查改成只比它們要比的東西：別的 change 的區塊逐 byte 相同；檔尾沒有多出換行
- [x] 1.4 `spec-change-parity` 加案例 `archive-settle-no-commit`

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] `scripts/spec-change.py`：`settle_traces` 寫這個 change 的區塊，輸出加 `trace_missing`，補進空清單的檔與它共用一份清單；驗證：`spec-stage`、`spec-change-answers` 0 失敗
- [x] 2.2 [after: 1.4, 2.1] `swift/Sources/IDDSpecChange/ArchiveSettle.swift` 做同樣的改動；驗證：`IDD_TEST_BIN` 指到編好的執行檔，`spec-stage` 0 失敗，`archive-settle-*` 各案例兩版相同
- [x] 2.3 [after: 2.1] `references/spec-wrapper.md` 第 5 步說明新欄位，`references/working-tree-writers.md` 的那一列，`CHANGELOG.md` 一筆；驗證：`spec-stage` 檢查契約提到 `trace_missing`
