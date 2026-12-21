測試在 `plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh`。

## 1. 測試

- [x] 1.1 `commit-issue-ref` 加 (g)：最後一個 commit 屬於別的 issue 時 exit 3、引用的 commit 恰好是最後幾個時印出範圍、沒有引用時不印；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `issue-ref.py` 加 `--range`；`idd-verify` Step 0.5 與 `usecase-routing.md` 改用它；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 這一批 #348 的條目補一句；驗證：內容檢查
