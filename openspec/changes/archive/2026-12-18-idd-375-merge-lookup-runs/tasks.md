測試在 `plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh`。Example 的檢查上方有 `spec-example: idd-close-merge-completeness / <Example 標題>`。

## 1. 測試

- [x] 1.1 新 suite `close-merge-lookup`：抽出 Step 1.55 有標記的區塊，在 bash 與 zsh 下對替身 `gh` 與真的 origin、clone 執行；驗證：修正前 25 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-close/SKILL.md` Step 1.55：jq 篩選式改成 `#\($n)`、區塊自己讀 issue 的建立時間、查不到時印獨立的一行、加上標記；驗證：suite 全過

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG `[Unreleased]` 加一條
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 close-merge-lookup、check-existing-work、merge-and-close-contract、spec-close-gate、repo-current-name、skill-positional-params、skill-arg-parsing、git-fixture-isolation；驗證：皆 0 失敗
