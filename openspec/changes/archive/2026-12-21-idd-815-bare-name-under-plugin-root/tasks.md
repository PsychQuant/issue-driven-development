測試在 `plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh`，每個 Example 的檢查上方有 `spec-example: distribution-detection / <Example 標題>`。

## 1. 測試

- [x] 1.1 bare name 在 pluginRoot 底下、只在根目錄、兩處同名、找不到目錄、目錄在 repo 之外、pluginRoot 不能用的五種寫法、沒有 pluginRoot、帶 `/` 的 source；驗證：改之前 15 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `marketplace-members.py`：兩條解析規則、兩種新的 not judged 原因；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗
- [x] 2.2 [after: 2.1] `references/distribution-detection.md` 的表與 not judged 清單、`idd-close` Step 6.5 的封閉列舉那一段；驗證：內容檢查

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
