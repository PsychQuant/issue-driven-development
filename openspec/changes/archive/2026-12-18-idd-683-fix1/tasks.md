測試在 `plugins/issue-driven-dev/scripts/tests/repo-current-name/test.sh`。

## 1. 測試

- [x] 1.1 掃描的 regex 多認四種寫法，清單加上 `discussion-capture.md` 與 `scripts/lib/discussions_api.py`（後者列為未接上並附理由）；新增 `idd-report` 取兩次現行名稱、Step 6 那一行在搜尋之前且在標記片段之外、config-protocol 寫明 `idd-verify` 仍受影響的檢查；驗證：只套用測試時 7 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-report` Step 6、`idd-ask` Step 2、`discussion-capture.md` 接上；`config-protocol.md` 的清單與 `idd-verify` 那一段；驗證：`repo-current-name` suite 全過

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG 的 #683 那一條補上；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 repo-current-name、report-graphql-calls、idd-ask、discussion-reader、discussion-skills；驗證：皆 0 失敗
