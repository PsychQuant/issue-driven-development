測試在 `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`，檢查上方有 `spec-example: local-ci-gate / The not-configured message names the template`。

## 1. 測試

- [x] 1.1 `idd-ci-gate` suite 加：有範本沒設定、有設定但沒有 `ci`、沒有範本、範本是符號連結、範本是資料夾、範本裡有指令但不執行；驗證：實作前 2 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-ci-gate.sh`：not-configured 的訊息在範本是一般檔案時多一句；驗證：suite 全過
- [x] 2.2 [after: 2.1] `references/config-protocol.md` 的 `ci` 一節寫明範本的固定檔名；CHANGELOG `[Unreleased]` 加一條

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate；驗證：皆 0 失敗
