測試在 `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh` 與 `plugins/issue-driven-dev/scripts/tests/idd-update-read/test.sh`。

## 1. 測試

- [x] 1.1 `gh-egress` 加 Example 新增的三列；`idd-update-read` 加「正文逐行印出」一項；驗證：修改前新加的列失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/heading_keep.py` 排除未上傳附件清單；`skills/idd-update/SKILL.md` Step 1 印出正文；驗證：兩個 suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 的 #345 條目補一句；驗證：內容檢查
