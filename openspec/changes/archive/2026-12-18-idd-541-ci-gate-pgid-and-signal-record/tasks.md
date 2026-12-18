測試在 `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh` 與 `scripts/tests/ci-gate-stopped/test.sh`，檢查上方有 `spec-example: local-ci-gate / The gate names its check's process group`。

## 1. 測試

- [x] 1.1 `ci-gate-stopped` suite：檢查還在跑時 stdout 已經有 `PGID=`，等於檢查的 process group，同一個 id 在某一個閘門資料夾的 `pgid` 檔；另一個行程對那一組送 SIGTERM 時閘門回 1、紀錄寫「ended by signal SIGTERM」與「did not end by itself」；`idd-all` Phase 4.5 提到 `PGID=` 與「被訊號終止」；驗證：實作前 7 項失敗
- [x] 1.2 `idd-ci-gate` suite：`PGID=` 等於檢查自己量到的 group、`pgid` 檔在 log 旁；自己結束的檢查沒有訊號那一句；沒有檢查時不印 `PGID=`；自己 `kill -KILL` 的檢查紀錄寫 SIGKILL；驗證：實作前 2 項失敗

## 2. 實作

- [x] 2.1 [after: 1.2] `idd-ci-gate.sh`：`run_group` 的 `started` 回呼、`run_command` 印 `PGID=` 並寫 `pgid` 檔、`exit_text`；驗證：兩個 suite 全過
- [x] 2.2 [after: 2.1] `idd-all` Phase 4.5 的說明、`references/config-protocol.md`、CHANGELOG `[Unreleased]`

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate、ci-gate-stopped，以及讀 `idd-all/SKILL.md` 的 suite；驗證：皆 0 失敗
