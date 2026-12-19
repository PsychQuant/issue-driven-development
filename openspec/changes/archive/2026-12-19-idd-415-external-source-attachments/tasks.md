測試在 `plugins/issue-driven-dev/scripts/tests/attachment-retention/test.sh`（`spec-example: issue-attachments / files of an external source by skill and repository`）；`attach-upload.py` 的 `--public-policy` 與 `--record-file` 在 `scripts/tests/attach-upload/test.sh` 的 (f) 組。

## 1. 測試

- [x] 1.1 新 suite `attachment-retention`（內容斷言）：idd-issue 的 adapter 與 Telegram 流程、共用規則那一節、idd-comment 的 task／步驟／鐵律、README 與 docs；驗證：修改前 35 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `rules/process-attachments.md` 新增〈外部來源帶來的檔案〉，scope 表的 idd-comment 列分開寫
- [x] 2.2 [after: 2.1] `skills/idd-issue/SKILL.md` Step 1 的 adapter 列、Telegram 流程與 fallback 範本、Step 4 檢查清單的 Telegram 那一項
- [x] 2.3 [after: 2.1] `skills/idd-comment/SKILL.md`：`retain_attachments` task、Step 2.7、鐵律；驗證：淨增 1005 bytes
- [x] 2.4 [after: 2.1] `README.md` 的 Telegram 列、`docs/commands.md` 的 `/idd-comment` 段；驗證：suite 37 項全過（bash 5 與 /bin/bash）
