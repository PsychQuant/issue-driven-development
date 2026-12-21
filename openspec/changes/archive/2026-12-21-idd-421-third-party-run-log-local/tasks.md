測試在 `plugins/issue-driven-dev/scripts/tests/multi-finding-third-party/test.sh`。

## 1. 測試

- [x] 1.1 新 suite：從 SKILL.md 抽出 Stage 4.5 的 `third-party-run-log` 區塊，在暫存 repo 照原文執行 Example 的每一列，另查 Stage 3 的標記、case 的分支與 #395 的指向；驗證：修改前 Stage 4.5 沒有這個區塊

## 2. 實作

- [x] 2.1 [after: 1.1] 新增 `scripts/run-log-local.sh`；`skills/idd-issue/SKILL.md` 的 Stage 3 加 `[third party]`、Stage 4.5 加區塊、決定表與 case 加 `third-party-local`；`references/usecase-routing.md` 同步；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 的 [Unreleased] 補上；驗證：內容檢查
