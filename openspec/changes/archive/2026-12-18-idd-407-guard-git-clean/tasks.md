測試在 `plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh` 的 J 節。先寫測試、看到失敗，再改。

## 1. 測試

- [x] 1.1 J1：用真的 git 在三種配置（`.claude` 部分被追蹤、完全未追蹤、寫進 `.gitignore`）各跑 16 種 `git clean` 形式，斷言歸檔被刪或保留；驗證：48 項通過（這一步驗的是 git 的行為，改 hook 前就通過）
- [x] 1.2 J2：hook 擋與不擋的形式（旗標合併與分開、`-n`、`git -C`、`--git-dir`、環境變數、`command`、`sudo`、同一行多個指令、子 shell、接路徑、歸檔附近與沒有歸檔的 repo、PowerShell 與 Monitor）與拒絕訊息的內容；驗證：改 hook 前 99 項失敗

## 2. 實作

- [x] 2.1 [after: 1.2] `hooks/archive-read-guard.py` 加 `_git_clean_in`、`_archive_deleting_git_clean` 與 `GIT_CLEAN_REASON`，接進 `_decide`；docstring 寫明規則與限制；驗證：`correction-archive` suite 在 bash 5 與 `/bin/bash` 3.2 下 0 失敗
- [x] 2.2 [after: 2.1] `skills/idd-edit/SKILL.md`〈Backup 管理〉、`README.md` 的 hook 說明、`CHANGELOG.md`（3.5.0 的警告與 `[Unreleased]` 的新條目）改成實際會刪的形式，寫明 hook 擋 Claude、擋不到人；驗證：`docs-catalog-sync`、`spec-path-refs` 通過

## 3. 收尾

- [x] 3.1 [after: 2.2] `spectra validate --all` 通過；`correct-flow`、`in-place-correction`、`git-fixture-isolation`、`verify-scratch-paths` 在兩種 bash 下 0 失敗
