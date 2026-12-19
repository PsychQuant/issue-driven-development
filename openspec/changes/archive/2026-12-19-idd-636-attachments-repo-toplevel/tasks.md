測試在 `plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh`（`spec-example: issue-attachments / where the target comes from`）。

## 1. 測試

- [x] 1.1 fixture f24–f32：內層沒有設定、legacy `.md`、符號連結、`origin` 的形狀與主機、沒有 `origin`、非 git 的上層目錄、同一個 repo 的另一份 clone 與 linked worktree、`--cwd`、submodule 與 `submodules: off`；驗證：修改前 27 項失敗（f32 另外 2 項）

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/process-attachments.sh` 的 `resolve_repo` 與 `origin_repo`；驗證：suite 199 項全過（bash 5 與 /bin/bash）
- [x] 2.2 [after: 2.1] `rules/process-attachments.md` 的說明改成新的規則
