測試：`plugins/issue-driven-dev/scripts/tests/issue-prs/test.sh`（helper 與 Step 1.5 加的那幾行）、`close-merge-lookup`（Step 1.55 的區塊）、`close-routing-outcome`（Step 4.5 的區塊）。`gh` 以替身回答。

## 1. 測試

- [x] 1.1 `issue-prs` suite：六種 status、只認完整寫法、fork 與無關的 clone、讀到早於 issue 的 PR 就停、讀滿十頁、用法錯誤、Step 1.5 的區塊在 bash 與 zsh 實跑；驗證：helper 與區塊都還沒有時全數失敗
- [x] 1.2 `close-merge-lookup` 與 `close-routing-outcome` 各加一段：`origin` 的 PR 是候選／讓 outcome 是 merged、裸 `#N` 不算、清單讀不到時不說「沒有」；驗證：兩個 suite 0 失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/issueprs.py` 與 `scripts/issue-prs.py`；驗證：`issue-prs` suite 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗
- [x] 2.2 [after: 2.1] `idd-close/SKILL.md` Step 1.5、1.55、4.5 各加呼叫與合併；驗證：三個 suite 照原文執行區塊
- [x] 2.3 [after: 2.2] `references/pr-issue-matching.md` 新增一節與呼叫點兩列；驗證：內容檢查

## 3. 收尾

- [x] 3.1 [after: 2.3] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
