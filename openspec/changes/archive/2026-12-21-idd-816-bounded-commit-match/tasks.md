## 1. 測試

- [x] 1.1 `tests/marketplace-members`：本機只有 `acme/h2#131` 的 commit 時不收窄（兩個 plugin 都留著）；驗證：換回 #816 的樣式時失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `marketplace-members.py` 改用 `issuerefs.git_ere`；`issueprs.grep_pattern` 刪掉，`issueprs.reference` 的裸寫法用 `issuerefs.precise`；`references/distribution-detection.md` 與 `idd-close` Step 6.5 的文字；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG `[Unreleased]` 一條；驗證：內容檢查
