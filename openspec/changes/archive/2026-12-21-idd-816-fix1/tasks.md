## 1. 測試

- [x] 1.1 `tests/marketplace-members`：沒有 commit 的 repo（git log 失敗）加一個宣告的 PR，候選不收窄、note 說本機歷史讀不到；驗證：改之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/marketplace-members.py` 的 `touched`；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG 併進 #816 那一條；驗證：內容檢查
