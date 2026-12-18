測試在 `plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh`，檢查上方有 `spec-example: actionability-gate / idd-plan pre-approves the tools its steps call`。

## 1. 測試

- [x] 1.1 `actionability-gate` suite：從 `idd-plan` 的 frontmatter 讀 `allowed-tools`，八個工具各一項、`Write` 與 `Edit` 不在清單；驗證：改 frontmatter 之前 8 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-plan/SKILL.md` 的 frontmatter 加八個工具；驗證：suite 全過
- [x] 2.2 [after: 2.1] CHANGELOG `[Unreleased]` 加一條

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 actionability-gate、skill-description-contract、discussion-skills；驗證：皆 0 失敗
