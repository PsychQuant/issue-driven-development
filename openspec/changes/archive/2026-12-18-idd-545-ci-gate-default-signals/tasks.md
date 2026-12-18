測試在 `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`，檢查上方有 `spec-example: local-ci-gate / The check starts with default SIGINT and SIGQUIT`。

## 1. 測試

- [x] 1.1 `idd-ci-gate` suite 加：`ci.command` 對自己送 SIGINT 與 SIGQUIT 並從 trap 結束；閘門在前景、在 `trap '' INT QUIT` 的 shell 底下、以 `&` 放到背景三種啟動方式都要 pass；紀錄只在啟動時有訊號被忽略時多一行，並只列被忽略的那幾個；驗證：實作前 4 項失敗（背景那一項回 fail）

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-ci-gate.sh`：`run_group` 以 `preexec_fn` 還原 SIGINT 與 SIGQUIT；`write_record` 在 `IGNORED_AT_START` 非空時多寫一行；驗證：suite 全過
- [x] 2.2 [after: 2.1] CHANGELOG `[Unreleased]` 加一條

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate、ci-gate-stopped；驗證：皆 0 失敗
