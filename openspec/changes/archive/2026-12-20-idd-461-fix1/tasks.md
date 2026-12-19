測試在 `plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh`，上方有 `spec-example: idd-worktree-isolation / what cleanup does with submodules`。

## 1. 測試

- [x] 1.1 拿掉「證明安全後清除」的測試，換成：五種含 submodule 的 worktree 都留著、exit 7、一行說明，`--force` 才清；沒有初始化過的照舊清；`idd-close` 的清理區塊照原文執行，結束碼 0、不說失敗；資料夾不見時 create 重建

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-worktree.sh`：刪掉 `submodules_removable`，改成 `holds_submodules`；`init_submodules` 從還在的上層資料夾找 repository
- [x] 2.2 [after: 2.1] `skills/idd-close` Step 6.7、`references/worktree-isolation.md`、CHANGELOG

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-worktree；驗證：皆 0 失敗
