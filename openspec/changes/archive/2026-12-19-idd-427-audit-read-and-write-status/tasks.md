測試在 `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh`。

## 1. 測試

- [x] 1.1 在 `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh` 加上 Example 的新列；驗證：區塊從 SKILL.md 取出實際執行；修改前 5 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] 改 `skills/idd-diagnose/SKILL.md`、`skills/idd-all-chain/SKILL.md`；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 的 [Unreleased] 補上；驗證：內容檢查
