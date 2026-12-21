## 1. 測試

- [x] 1.1 `tests/ic-stale`：本機的 `docs: a note (o/r#5)` 不列進提示；驗證：改之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `ic-stale.py` 改用 `issuerefs.git_ere`，開頭的說明跟著改；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG `[Unreleased]` 一條；驗證：內容檢查
