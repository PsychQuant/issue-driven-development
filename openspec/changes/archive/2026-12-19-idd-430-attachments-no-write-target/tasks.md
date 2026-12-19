測試在 `plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh`（`spec-example: idd-issue-multi-finding-source / attachments by target and attachment count`）。

## 1. 測試

- [x] 1.1 新 suite `attach-upload`：替身 `gh` 記錄每一次呼叫；案例 (a) 沒有寫入權、(b) 沒有附件、(c) level 空的或不認得、(e) 有寫入權（#286 的 ASCII 檔名與撞名換名）、(f) `--public-policy skip`、(g) 呼叫錯誤、(h) 清單寫不進 body；驗證：script 不存在時全部失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/attach-upload.py`；驗證：suite 77 項全過（bash 5 與 /bin/bash）
- [x] 2.2 [after: 2.1] `skills/idd-issue/SKILL.md`：Step 0 的 task、Step 1 硬性規則、adapter 表上方那句、pasted-image 的交接說明、Step 4 區塊與檢查清單改成呼叫 script；驗證：SKILL.md 淨減 1.4 KB，`skill-positional-params`、`skill-arg-parsing` 通過
- [x] 2.3 [after: 2.1] `rules/process-attachments.md` 的 scope 表 idd-issue 那一列
