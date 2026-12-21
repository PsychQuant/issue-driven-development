測試在 `plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh`。

## 1. 測試

- [x] 1.1 `tracker-check` 檢查 idd-diagnose 在 Step 0.5 之前呼叫 helper，並照原文執行 Phase 0.4 的區塊（tracker root 不被問）；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] idd-diagnose 加 Step 0.4；chain 的 Phase 0.4 先排除 tracker root；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 這一批 #357 的條目補一句；驗證：內容檢查
