測試在 `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`。每個 Example 的檢查上方有 `spec-example: verify-followup-ledger / <Example 標題>`。搜尋與權限查詢走 suite 的 stub `gh`，不連網路。

## 1. 測試

- [x] 1.1 pending 列的四個 Example、`keys` 與 `seen`、`pending` 指令的九種搜尋結果；驗證：實作之前 52 項失敗
- [x] 1.2 [after: 1.1] Step 5b、Step 0 task、`references/followup-ledger.md` 與 Section 4.2 的文字檢查；既有三項配合改寫（退回留言只剩 `read` 失敗、貼不出去時不建立、被拒的 finding 走 `not_filed`）；驗證：改文字之前 32 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `followup-ledger.py`：`pending` outcome 與 `intent`、decisions 的 `pending`／`not_filed`／`keys`、輪的 `seen`、`apply` 印出的 `pending`、`Pending:` 稽核行；驗證：suite 的 apply 區段通過
- [x] 2.2 [after: 2.1] `followup-ledger.py pending`：取現行名稱（`repo-current.py` 的 `current`）、搜尋、逐筆回正文核對整行、作者的寫入權；驗證：suite 的 pending 區段通過，並對 GitHub 唯讀實跑一次（不存在的鍵回 `none`）
- [x] 2.3 [after: 1.2] `references/followup-ledger.md`、`idd-verify` Step 5b、Section 4.2；驗證：suite 的文字檢查

## 3. 收尾

- [x] 3.1 [after: 2.3] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 followup-ledger suite；驗證：0 失敗
