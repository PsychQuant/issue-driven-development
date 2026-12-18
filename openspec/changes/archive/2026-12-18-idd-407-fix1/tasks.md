測試在 `plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh` 的 J 節。先寫測試、看到失敗，再改。

## 1. 測試

- [x] 1.1 Example「git clean with -x or -X passes only as the whole command」：包裝（`xargs`、`find -exec`、`env -S`）、`cd`、前一個指令、環境變數、`sudo`、`git -C`、git 的路徑、`--exclude`、`-e`；驗證：改 hook 前除了 `find -exec` 那一個以外都通過（不被擋），測試失敗
- [x] 1.2 Example「git-clean as a program name」：`git-clean`、帶路徑、`.exe`、經 `xargs`，以及不帶 `x` 與沒有歸檔時放行；驗證：改 hook 前五個該擋的都不被擋（1.1 與 1.2 合計 32 項失敗）
- [x] 1.3 Example「git clean forms that keep the archive are allowed」：拿掉 `git status && git clean -fX`，加上 `git clean --force -x --quiet` 與 `git clean -nx`

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] `_git_clean_in` 改成新條件，加 `_GIT_CLEAN_NAMES` 與 `_BARE_CLEAN_FLAG`；`GIT_CLEAN_REASON` 與 docstring 跟著改；驗證：`correction-archive` suite 在 bash 5 與 `/bin/bash` 3.2 下 0 失敗
- [x] 2.2 [after: 2.1] `skills/idd-edit/SKILL.md`、`README.md`、`CHANGELOG.md` 的文字與行為一致；驗證：`docs-catalog-sync`、`spec-path-refs` 通過

## 3. 收尾

- [x] 3.1 [after: 2.2] `spectra validate --all` 通過；`spec-change.py links` 回報沒有缺的標記
