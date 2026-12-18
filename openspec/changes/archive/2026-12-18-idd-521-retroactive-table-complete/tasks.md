測試在 `plugins/issue-driven-dev/scripts/tests/close-retroactive-table/test.sh`，Example 的檢查上方有 `spec-example: idd-close-retroactive / what each step does in the retroactive mode`。

## 1. 測試

- [x] 1.1 新 suite `close-retroactive-table`；驗證：修改前 7 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-close/SKILL.md` 的 Retroactive 表：補上 Step 0.5、1、1.4、1.55、3.5、3.6、5、6.3、6.8、7 的列，表前寫明表是封閉的；驗證：suite 全過

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG `[Unreleased]` 加一條
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 close-retroactive-table、check-closed-without-summary、skill-positional-params；驗證：皆 0 失敗
