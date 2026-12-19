測試在 `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`。每個 Example 的檢查上方有 `spec-example: verify-followup-ledger / <Example 標題>`。

## 1. 查證

- [x] 1.1 對照 #753 合併的版本確認第 1、3 項已經一致；驗證：`git show origin/main:…/test.sh` 與 `…/SKILL.md` 的對應行

## 2. 測試

- [x] 2.1 [after: 1.1] 第 2 項的三個文字檢查（既有文字，補上檢查）；第 4 項的四個文字檢查與 Step 4 的兩個前提檢查；驗證：改文字之前第 4 項有 3 項失敗

## 3. 實作

- [x] 3.1 [after: 2.1] Step 5b 寫明 `--report-id` 用 master 的留言 id；驗證：suite 通過

## 4. 收尾

- [x] 4.1 [after: 3.1] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 4.2 [after: 4.1] 在 bash 5 與 `/bin/bash` 3.2 跑 followup-ledger suite；驗證：0 失敗
