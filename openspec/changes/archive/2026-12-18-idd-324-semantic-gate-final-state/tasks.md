測試在 `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`。

## 1. 測試

- [x] 1.1 新 suite：把 Step 1.6 的三個標記區塊（`issue-commits`、`test-file-pattern`、`added-then-deleted`）依序抽出，在 throwaway repo 裡以 bash 與 `zsh -f` 照原文執行；案例 (a)–(g)、merge commit 歷史、Pattern 1 的三種情形、查不成的兩種情形、helper 的用法錯誤與 git 失敗、Step 1.6 的文字；驗證：實作前 64 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/close-final-state.py`：一次不帶 pathspec、關掉改名偵測的 `git log`，取每個檔最舊與最新一筆；結束碼 0／2／3；驗證：suite 的 helper 區段全過
- [x] 2.2 [after: 2.1] `skills/idd-close/SKILL.md` Step 1.6：`issue-commits` 與 `added-then-deleted` 區塊、表格第 1 與第 3 列、pseudo-code 的三段順序與查不成的警告、選項 (c)；Orchestrated close 表的 Step 1.6 那一列；鐵律一句；驗證：suite 全過，`close-test-file-pattern` 仍全過
- [x] 2.3 [after: 2.2] `plugins/issue-driven-dev/CLAUDE.md` 的 Two-Tier Gate 表；驗證：內容檢查

## 3. 收尾

- [x] 3.1 [after: 2.3] CHANGELOG 的 [Unreleased] 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 以 bash 5 與 `/bin/bash` 3.2 跑新 suite 與讀到 `skills/idd-close/SKILL.md`、`CLAUDE.md` 的 suite，另跑 `git-fixture-isolation`、`skill-positional-params`、`skill-arg-parsing`；驗證：皆 0 失敗
