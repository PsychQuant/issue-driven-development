## 1. 測試

- [x] 1.1 `scripts/tests/baseline-tag-target/test.sh`：Example「the fetch and push destinations decide」每一列，加上 Step 3.6 的呼叫帶 `--remote`；驗證：改之前 8 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `baseline-tag.py place --remote`，讀 `remote.<name>.url` 與所有 `pushurl`；`skills/idd-issue/SKILL.md` Step 3.6 帶上 `--remote "$PUSH_REMOTE"` 並更新表格；驗證：bash 5 與 `/bin/bash` 各 167 項、0 失敗
