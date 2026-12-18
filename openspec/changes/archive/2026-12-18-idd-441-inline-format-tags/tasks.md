測試在 `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh` 的 J 段（檢查上方有 `spec-example: in-place-correction / inline formatting tags in a replacement`）與 `scripts/tests/edit-run/test.sh` 的 A15。先寫測試、看到失敗，再改。

## 1. 測試

- [x] 1.1 為 Example 表每一列寫檢查，外加訊息列出標籤、SKILL 閘門表列出 14 個名稱、prepare 記為 `unclosed-block`；驗證：改 helper 前 in-place-correction 有 21 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `_TRACKED_TAGS` 加上 14 個行內格式標籤，`_unpaired_format_tags` 逐名稱計數；`_compose` 在替換內容不成對時 exit 6；驗證：`bash plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh` 全過
- [x] 2.2 [after: 2.1] `skills/idd-edit/SKILL.md` 閘門表列出 14 個名稱；驗證：1.1 的 SKILL 檢查通過

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 in-place-correction、correct-flow、edit-run、idd-edit、idd-edit-contract；驗證：0 失敗
