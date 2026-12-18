測試在 `plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh` 的 J 節。

## 1. 測試

- [x] 1.1 Example「what git clean deletes」：加上從 `.claude`、`.claude/.idd`、歸檔目錄與 `edits` 目錄執行單獨的 `-fx`、`-fX`（保留），以及從 `.claude/.idd` 執行 `-fx .`（刪除），三種配置；驗證：27 項通過。這一步量的是 git 的行為，hook 不必改，所以沒有先失敗的階段

## 2. 文字

- [x] 2.1 規格、hook docstring、CHANGELOG 的限制 (a) 改成：工作目錄不在歸檔附近時，`git -C <repo> clean -fdx`、`cd <repo> && git clean -fdx`、`--git-dir`、`--work-tree`、`GIT_DIR`、`GIT_WORK_TREE` 不檢查；驗證：三處文字一致

## 3. 收尾

- [x] 3.1 [after: 1.1, 2.1] 七個 suite 在 bash 5 與 `/bin/bash` 3.2 下 0 失敗；`spectra validate --all` 與 `spec-change.py links` 通過
