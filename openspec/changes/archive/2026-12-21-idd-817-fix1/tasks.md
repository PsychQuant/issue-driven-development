## 1. 測試

- [x] 1.1 `tests/ic-stale`：六個 PR 指標、第六個有沒通過的報告時列出沒讀的 PR；十二個 commit 每個一行；驗證：改之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/ic-stale.py` 的 `reports_after`、`run`；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG 併進 #817 那一條；驗證：內容檢查
