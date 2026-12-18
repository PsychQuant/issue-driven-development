測試在 `plugins/issue-driven-dev/scripts/tests/edit-run/test.sh` 的 A17（檢查上方有 `spec-example: issue-write-back / the label of the visible line`）與 `scripts/tests/issue-write-back/test.sh` 的 E 段。先寫測試、看到失敗，再改。

## 1. 測試

- [x] 1.1 A17：Example 第一張表每一列；E 段：第二張表三列與規則檔寫出兩種標籤；驗證：改 helper 前 A17 有 13 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] helper：`--note-label`、`NOTE_LABELS`、`NOTE_LINE_RE` 認兩種形狀、旗標的兩種拒絕；驗證：A17 全過
- [x] 2.2 [after: 2.1] `skills/idd-close/SKILL.md` Step 3.6 的過濾加上英文標籤；`skills/idd-edit/SKILL.md` 與 `rules/issue-write-back.md` 的說明；驗證：`bash plugins/issue-driven-dev/scripts/tests/issue-write-back/test.sh` 全過

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 edit-run、issue-write-back、in-place-correction、idd-edit、idd-edit-contract、skill-description-contract；驗證：0 失敗
