測試在 `bundle-epic-create`、`baseline-tag-target`、`baseline-tag-guard`、`baseline-tag-remote-head` 四個 suite。

## 1. 測試

- [x] 1.1 四個 suite 的 stub `gh` 只認 REST，其他呼叫失敗；驗證：修改前紅

## 2. 實作

- [x] 2.1 [after: 1.1] 改 `skills/idd-issue/SKILL.md` 的兩處；驗證：四個 suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 的 [Unreleased] 補上；驗證：內容檢查
