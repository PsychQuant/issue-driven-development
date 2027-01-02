## 1. 測試

- [x] 1.1 Example「what is no trace block」：`spec-stage` 對每一列跑 `links`，再跑兩次 `archive-settle`；驗證：除了圍欄示範完整區塊的那一列，其餘各列在修正前的程式上失敗
- [x] 1.2 Example「specs made at random」：`spec-stage/random_specs.py` 用固定種子產生規格，與逐行慢慢讀的結果比對；驗證：修正前的程式在每一個種子都失敗
- [x] 1.3 Example「what the main specs hold after the archive」新增的列：圍欄沒有關上；驗證：修正前的程式回 `ok`，而且寫了檔
- [x] 1.4 Example「which trace blocks come back after the archive」與「which requirements get a trace block of the change」新增的列，以及 `--!>` 的檔名；驗證：只有 `--!>` 那一項在修正前失敗，其餘是原本的行為
- [x] 1.5 一份有四萬個開頭行的規格，`links` 一分鐘內要有回答；驗證：修正前的程式超過一分鐘
- [x] 1.6 `spec-change-parity` 加隨機規格的六個案例與圍欄沒有關上的一個案例；驗證：兩版相同

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4, 1.5] requirement「What only begins a trace block is text」：`scripts/spec-change.py` 改 `TRACE_RE`，`plain_text`、`retrace`、`trace_blocks` 與 `put_traces` 都用它；驗證：`spec-stage`、`spec-change`、`spec-change-answers` 0 失敗
- [x] 2.2 [after: 1.6] Swift 版做同樣的改動，樣式加進 `make_python_text.py` 的表；驗證：`IDD_TEST_BIN` 指到編好的執行檔，`spec-stage`、`spec-change-answers` 與 `spec-change-parity` 0 失敗，套件的單元測試通過
- [x] 2.3 契約第 5 步寫明 `mismatch` 也包括沒有關上的圍欄，`trace_missing` 的原因改成實際的範圍；`CHANGELOG.md` 三筆跟著改
