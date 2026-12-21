## 1. 測試

- [x] 1.1 `tests/ci-gate-stopped`：同一個 clone 上兩次 gate 重疊，第二次在第一次的 submodule 步驟寫入之後才開始、最後結束；之後 clone 的設定沒有 `submodule.*`；驗證：改之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/idd-ci-gate.sh` 的 `restore_submodule_config`：只放回這次步驟改的 key，而且只在它仍是這次給的值時；驗證：`ci-gate-stopped`、`idd-ci-gate` 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG 併進 #827 那一條；驗證：內容檢查
