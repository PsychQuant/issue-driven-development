測試在 `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh` 與 `plugins/issue-driven-dev/scripts/tests/blocked-by-handler/test.sh`。

## 1. 測試

- [x] 1.1 在兩個 suite 加上 Example 的每一列；驗證：修改前 9 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] 改 `skills/idd-diagnose/SKILL.md`、`skills/idd-issue/SKILL.md`、`rules/append-vs-modify.md`、`references/ic-r011-checkpoint.md`；驗證：兩個 suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 的 [Unreleased] 補上；驗證：內容檢查
