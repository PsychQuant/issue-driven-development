測試在 `plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh`。

## 1. 測試

- [x] 1.1 suite 改成執行 skill 的那一段，加上 Example 的每一列；驗證：修改前 18 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] 改 `skills/idd-issue/SKILL.md` Stage 4.5；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 的 [Unreleased] 補上；驗證：內容檢查
