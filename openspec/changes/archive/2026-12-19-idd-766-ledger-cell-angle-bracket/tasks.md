測試在 `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`，Example 的檢查上方有 `spec-example: verify-followup-ledger / a title that would hide the rest of the table`。

## 1. 測試

- [x] 1.1 標題含 `<!--`、標題與原因含 tag 的一組檢查（表格列、稽核行、第一行以下不含 `<`、`read` 讀回原文）；驗證：實作之前 4 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `followup-ledger.py` 的 `cell()` 把 `<` 換成 `＜`；驗證：suite 通過

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 followup-ledger suite；驗證：0 失敗
