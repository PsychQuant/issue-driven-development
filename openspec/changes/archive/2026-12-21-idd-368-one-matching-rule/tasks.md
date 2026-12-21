## 1. 測試

- [x] 1.1 `issue-refs`：模組的 PR body 表、索引與 helper 在同一組 fixture 上的分法相同、skill 與索引 script 沒有自己的 pattern；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/issuerefs.py`；`check-existing-work.sh` import 它；驗證：`check-existing-work` 既有 suite 不變、全過
- [x] 2.2 [after: 2.1] `pr-ref-index.py` 改用模組，輸出 `mentions`、`mention_only_in_view`、`dropped.pr_older_than_issue`、`time_check_skipped`；驗證：`issue-refs` 與 `pr-ref-index` 通過
- [x] 2.3 [after: 2.2] idd-list SKILL（Step 2 的 `createdAt`、Step 3.5 指向契約、footer 一行）與契約的呼叫點表；驗證：`issue-refs` 的文字斷言通過
