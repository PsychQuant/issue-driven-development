**GitHub-side tracker**: #836

## Why

主工作樹被另一個 session 佔用時，`idd-implement` Step 0.4 用 `idd-clone.py create` 建 `.claude/worktrees/clone-<N>/`。`idd-close` Step 6.7 只清 `idd-<N>/` 這種 linked worktree，所以 clone 在 issue 關閉後一直留在磁碟上，也沒有指令列得出來。

## What Changes

- `idd-clone.py list`：每個 clone 一行（issue 號、路徑、branch、未 commit 的改動、沒有任何 remote-tracking ref 走得到的 commit）。
- `idd-clone.py cleanup <N>`：只在 clone 裡的東西都在 origin 上、而且沒有人在裡面工作時才刪；其他情況留著並印出原因。
- `idd-close` Step 6.7 在 `idd-worktree.sh cleanup` 之後呼叫它，best-effort，不擋 close。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `concurrent-session-tree-lock`

## Impact

- Affected specs: `concurrent-session-tree-lock`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/workdirs.py`, `plugins/issue-driven-dev/scripts/tests/idd-clone-cleanup/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/idd-clone.py`, `plugins/issue-driven-dev/skills/idd-close/SKILL.md`, `plugins/issue-driven-dev/references/worktree-isolation.md`, `plugins/issue-driven-dev/references/working-tree-writers.md`
