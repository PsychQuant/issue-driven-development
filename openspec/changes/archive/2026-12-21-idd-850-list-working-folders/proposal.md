**GitHub-side tracker**: #850

## Why

`idd-worktree.sh` 的 `list` 與 `cleanup` 只認 `.claude/worktrees/idd-<N>`。用其他名稱或放在其他位置的 linked worktree，結案後沒有步驟會清，也沒有指令列得出來；在一個 repo 裡 57 個 worktree 只列得出 1 個，其中 4 個是 detached HEAD、各有一個沒有任何 branch 指到的 commit。`idd-all-chain` Step 0.5 建議用 `git worktree add` 隔離 cluster branch，卻沒有說建在哪裡、由誰清。

## What Changes

- 新指令 `scripts/idd-workdirs.py list`：列出 repo 的每一個 linked worktree（不限名稱與位置）與 `.claude/worktrees/` 底下的獨立 clone，每個一行：路徑、branch、PR 狀態、有沒有改動或未追蹤的檔案、有沒有任何 branch 或 tag 都沒指到的 commit；detached HEAD 特別標出。只列出，不刪。
- `idd-all-chain` Step 0.5：主資料夾不能用時，cluster branch 建在 `idd-clone.py create <最小的 root 號>` 的獨立 clone 裡，由那張 root 的 `idd-close` 清掉。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-worktree-isolation`
- `idd-all-chain`

## Impact

- Affected specs: `idd-worktree-isolation`, `idd-all-chain`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/idd-workdirs.py`, `plugins/issue-driven-dev/scripts/tests/idd-workdirs/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/lib/workdirs.py`, `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`, `plugins/issue-driven-dev/references/worktree-isolation.md`
