測試在 `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`。每個 Example 的檢查上方有 `spec-example: verify-followup-ledger / <Example 標題>`。suite 用 `lib/ghread.py` 的測試接口（`IDD_CLOSE_STAGE_TEST=1` 與 `IDD_GH`）接一個 stub，不連網路。

## 1. 測試

- [x] 1.1 suite 開頭接上 stub `gh`（依登入名稱回權限），新增「只有讀取權的成員」「查不到權限」「每個作者只查一次」「`writer`」「沒有寫入權的帳號跑 `apply`」與 Step 5b 文字的檢查；驗證：實作之前 27 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `followup-ledger.py`：`writes`、`trusted`、`marked_comments`；`read` 的 `writer` 與查不到權限時的 `error`；`apply` 的拒絕；驗證：suite 的 read 與 apply 區段通過
- [x] 2.2 [after: 2.1] `idd-verify` Step 5b 加一段 `writer` 的規則，`legacy` 是 `null` 的原因補上查不到權限；驗證：suite 的文字檢查

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 followup-ledger suite；驗證：0 失敗
