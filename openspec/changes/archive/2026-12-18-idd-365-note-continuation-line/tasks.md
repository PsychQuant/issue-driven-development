測試在 `plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh`，Example 的檢查上方有 `spec-example: idd-close-residue-acknowledgement / the lead line of a comment`。

## 1. 測試

- [x] 1.1 `residue-prepend-note` 加上 B4b、B4c、B4d 與 D7；驗證：修改前 3 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-close/SKILL.md` Step 3.6 的 jq：找分隔線時不把以數字或第 7 個 `#` 接續的行當成標題；驗證：suite 全過

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG `[Unreleased]` 加一條
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 residue-prepend-note、issue-write-back、skill-positional-params；驗證：皆 0 失敗
