測試在 `plugins/issue-driven-dev/scripts/tests/multi-finding-third-party/test.sh`。

## 1. 測試

- [x] 1.1 新 suite 加 linked worktree（`git check-ignore`、`git add -A` 不收）、`.gitignore` 的 `!*.jsonl`（停下）、#55 carve-out（仍被忽略）三種；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `run-log-local.sh` 用 `--git-path`、寫完用 `check-ignore` 核對；Stage 4.5 區塊在 exit 3 時停下；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 這一批 #421 的條目補一句；驗證：內容檢查
