測試在 `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`，檢查上方有 `spec-example: local-ci-gate / The not-configured message names an old config file that holds a command`。

## 1. 測試

- [x] 1.1 `idd-ci-gate` suite 加「只有舊位置設定」的 repo：回 3、指令沒有執行、訊息指名舊檔與搬移指令、不含指令內容；照印出的工具搬移後閘門通過；舊檔沒有 `ci`、只有 `ci.mode`、空指令、不是 JSON、是連結時不提；新舊並存時改說手動複製；新位置有指令時照常執行；驗證：實作前 5 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-ci-gate.sh`：`legacy_has_command` 與 not-configured 訊息的兩種句子；驗證：suite 全過
- [x] 2.2 [after: 2.1] `references/config-protocol.md` 的 `ci` 一節寫明舊位置不被閘門讀取與訊息的行為；CHANGELOG `[Unreleased]` 加一條

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate；驗證：皆 0 失敗
