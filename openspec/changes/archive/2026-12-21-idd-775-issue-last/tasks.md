測試在 `plugins/issue-driven-dev/scripts/tests/issue-last/test.sh`。

## 1. 測試

- [x] 1.1 新的 `issue-last` suite：引數的每一列、marker、sources、find 的每一列、check 的每一列、skill 與 reference 的指向；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/issue-last.py` 與 `references/issue-last.md`；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `skills/idd-issue/SKILL.md` 加入口；`README.md`、`references/usecase-routing.md`、`docs/commands.md` 同步；`CHANGELOG.md` 的 [Unreleased] 補上；驗證：內容檢查與掃描 suite
