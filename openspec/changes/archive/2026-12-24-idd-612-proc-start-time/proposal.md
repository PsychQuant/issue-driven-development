**GitHub-side tracker**: #612

## Problem

Linux 上 `ps -o lstart=` 的值由開機時間加上行程的 tick 數算出來，系統時鐘被調整之後可能改變。同一個活著的 session 的鎖因此可能被判成 PID 重用而回收。

## Root Cause

- `idd-tree-lock.sh` 在每個平台都只用 `ps` 讀啟動時間。

## Proposed Solution

- 讀得到 `/proc/<pid>/stat` 時改用第 22 欄，記成 `start=proc:<boot id>:<tick 數>`（tick 數從開機算起，所以連同是哪一次開機）；讀不到時照舊用 `ps`。
- 比對只用鎖記的那一種來源；那個來源現在讀不到就是不明，照舊只看 PID。
- 新的值不寫進 `pid_start=`：同一台機器上的舊版會拿那一行跟 `ps` 比，誤收活著的鎖。

## Non-Goals

- 沒有記啟動時間的舊格式鎖仍只看 PID。
- 不改 macOS 的行為。

## Success Criteria

- 指令名稱含空白、括號、換行時仍讀到第 22 欄。
- 兩種來源的值不互相比較；不明時不回收。

## Impact

- Affected specs: `concurrent-session-tree-lock`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/idd-tree-lock.sh, plugins/issue-driven-dev/scripts/tests/idd-tree-lock/test.sh, plugins/issue-driven-dev/references/worktree-isolation.md, plugins/issue-driven-dev/CHANGELOG.md
