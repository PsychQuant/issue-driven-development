測試在 `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`。每個 Example 的檢查上方有 `spec-example: verify-followup-ledger / <Example 標題>`。

## 1. 測試

- [x] 1.1 第 2、4、5、6 項各一組檢查，第 1、3 項的文字檢查，第 7、8、9 項補強既有測試；驗證：實作之前 14 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `followup-ledger.py`：列的 `titled` 與 `retitle` 的輪次判斷、同輪同 `key` 的拒絕、縮排行不收、標記只看程式碼區塊外；驗證：suite 通過
- [x] 2.2 [after: 2.1] `idd-verify` Step 5b：`new` 的例外、兩種對應同時成立時的優先順序；驗證：suite 的文字檢查

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 followup-ledger suite；驗證：0 失敗
