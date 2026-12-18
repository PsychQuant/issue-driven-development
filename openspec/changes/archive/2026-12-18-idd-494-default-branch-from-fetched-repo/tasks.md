測試在 `plugins/issue-driven-dev/scripts/tests/origin-repo/test.sh`、`close-merge-lookup/test.sh`、`spec-close-gate/test.sh`，每個 Example 的檢查上方有 `spec-example: idd-close-merge-completeness / <Example 標題>`。

## 1. 測試

- [x] 1.1 新 suite `origin-repo`：三種回答、不印憑證、用法錯誤、`default-branch` 的四種情形
- [x] 1.2 `close-merge-lookup` 加上 `origin` 是同一個 repo、另一個 repo、另一個 repo 而連不上、讀不成 repo、`gh repo view` 失敗；驗證：接上之前 16 項失敗
- [x] 1.3 `spec-close-gate` 加上 `origin` 是另一個 repo 的三種情形；驗證：接上之前 1 項失敗，既有的「`gh repo view` 失敗就停下」不變

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/origin-repo.py`
- [x] 2.2 [after: 2.1] `skills/idd-close/SKILL.md` Step 1.55 與 Step 1.57 接上；驗證：三個 suite 全過

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 origin-repo、close-merge-lookup、spec-close-gate、spec-archive-local、merge-and-close-contract、skill-positional-params、skill-plugin-root；驗證：皆 0 失敗
