測試在 `plugins/issue-driven-dev/scripts/tests/idd-list-merged-work/test.sh`。

## 1. 測試

- [x] 1.1 `idd-list-merged-work` 的兩項改成 #15 也在不完整的清單裡（它有 open PR、merged 清單沒讀到）；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `pr-ref-index.py` 的 `merged_work` 讀 helper 的 errors；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 這一批 #581 的條目補一句；驗證：內容檢查
