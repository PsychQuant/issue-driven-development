## 1. 測試

- [ ] 1.1 Example「odd names in the block of the change」：`spec-stage` 對每一列跑 `archive-settle`；驗證：除了小標題與示範開頭的兩列，其餘各列在修正前的程式上失敗
- [ ] 1.2 Example「specs made at random」新增的兩列：`random_specs.py` 產生列著私人檔名的區塊；驗證：修正前的程式在每一個種子都失敗
- [ ] 1.3 Example「which trace blocks come back after the archive」與「which requirements get a trace block of the change」新增的列：`### Part` 標題、沒關上的圍欄、圍欄裡的區塊；驗證：標題與圍欄沒關上的那幾項在修正前失敗，圍欄裡的區塊是原本的行為
- [ ] 1.4 Example「what the main specs hold after the archive」的「adds `Beta`」那一列有了照它做的測試；驗證：只在 MODIFIED 時檢查圍欄的程式會失敗
- [ ] 1.5 `spec-change-parity` 加上面各種情況的案例，兩版的回答與寫出的規格都比

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2, 1.3] requirement「What only begins a trace block is text」與「A trace block that the archive took out is put back」：`scripts/spec-change.py` 加 `unread`，`requirements` 加 `whole`，`settle_traces` 說出不見的區塊；驗證：`spec-stage`、`spec-change`、`spec-change-answers` 0 失敗
- [ ] 2.2 [after: 1.5] Swift 版做同樣的改動，樣式表跟著改；驗證：`IDD_TEST_BIN` 指到編好的執行檔，`spec-stage` 0 失敗，套件的單元測試通過，1.5 的案例兩版相同
- [ ] 2.3 契約第 5 步的 `mismatch` 與 `trace_missing`、`CHANGELOG.md` 的三筆跟著改
- [ ] 2.4 [after: 2.2] `swift-executable` 的上限用編好的執行檔量過，改成量到的數字
