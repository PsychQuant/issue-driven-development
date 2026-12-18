測試在 `plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh`，Example 的檢查上方有 `spec-example: idd-close-routing-outcome / where the outcome comes from`。

## 1. 測試

- [x] 1.1 `close-routing-outcome`：替身 `gh` 檢查 `-q` 與 `--repo`；新增「呼叫端沒給 PR 號、Step 1.5 找到宣告的已合併 PR」與沒有 PR 的六種情形；檢查 `references/agent-routing.md` 的範例；驗證：修改前 16 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-close/SKILL.md` Step 4.5：六列的表、`$PR_NUMBER` 的來源、沒有 PR 時讀 `origin` 的預設 branch；驗證：suite 全過
- [x] 2.2 [after: 2.1] `references/agent-routing.md` 的範例帶 `--repo`、列出同樣的六列

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 close-routing-outcome、origin-repo、skill-positional-params、skill-plugin-root、skill-arg-parsing；驗證：皆 0 失敗
