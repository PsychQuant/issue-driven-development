## 1. 測試

- [x] 1.1 `tests/idd-workdirs`：另一個 repo 的 clone 在同名 branch 上，pr 欄是 unknown；本 repo 的 clone 照舊；驗證：改之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/workdirs.py` 的 `listing`、`repo_key`、`origin_key`；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG 併進 #850 那一條；驗證：內容檢查
