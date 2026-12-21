## 1. 測試

- [x] 1.1 `tests/cloud-session`：開著的 PR 的正文更新不了時，Phase 5 以 1 結束、不說已更新、說 PR 保留原文；驗證：改之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-all/SKILL.md` Phase 5：只在 `pr-edit` 成功時印 `body refreshed`，失敗時停下；驗證：`cloud-session` 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG 併進 #832 那一條；驗證：內容檢查
