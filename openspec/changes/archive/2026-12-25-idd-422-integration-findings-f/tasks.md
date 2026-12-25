## 1. 測試

- [x] 1.1 Example「the last line of a block that refuses」「the last line of the other stops」：`clarity-rows`、`clarity-gate`、`tracker-check`、`superpowers-staging` 照原文執行區塊；驗證：在改動之前的 skill 上失敗
- [x] 1.2 Example「who imports the module」：`issue-refs` 比對封閉清單與實際的 import；驗證：在改動之前的規格上失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-diagnose` 每一個停下的區塊印那一行，並寫明沒有區塊印時自己寫；驗證：上面四個 suite 0 失敗
- [x] 2.2 [after: 1.2] 兩份清單補上 `scripts/open-corrections.py` 與 `--accept-no-cross-model`；驗證：`issue-refs` 與 `tables_check.py` 0 失敗
