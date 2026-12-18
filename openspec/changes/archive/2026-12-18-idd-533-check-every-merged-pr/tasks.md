測試在 `plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh`，Example 的檢查上方有 `spec-example: idd-close-merge-completeness / every candidate is checked`。

## 1. 測試

- [x] 1.1 `close-merge-lookup` 加上多個候選的案例（別張 issue 的 PR 在前、順序相反、兩個都乾淨、只有一個、head 不是 commit id）；驗證：修改前 20 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-close/SKILL.md` Step 1.55：jq 印出每一個候選，逐一呼叫 helper，警告帶上 PR 號；驗證：suite 全過
- [x] 2.2 [after: 2.1] `references/pr-issue-matching.md` 呼叫點表的 Step 1.55 那一列

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 close-merge-lookup、check-existing-work、merge-and-close-contract；驗證：皆 0 失敗
