## 1. 測試

- [x] 1.1 `tests/idd-workdirs`：`loose=0` 而 reflog 有孤立 commit 的 worktree、amend 過的 branch、submodule；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `lib/workdirs.py` 的 `own_log`、輸出欄位、文件；驗證：上述測試通過

## 3. 收尾

- [x] 3.1 在 bash 5 與 `/bin/bash` 3.2 跑改到的 suite；驗證：皆 0 失敗
