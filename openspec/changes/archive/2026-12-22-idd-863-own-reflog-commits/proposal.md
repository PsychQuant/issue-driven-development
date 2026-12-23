**GitHub-side tracker**: #863

## Why

`idd-workdirs.py list` 的 `loose=` 只算工作樹 HEAD 走得到的 commit。只有工作樹自己的 reflog 指得到的 commit 不算也不提示，而 `git worktree remove` 會連那份 reflog 一起刪掉；`references/worktree-isolation.md` 還寫成刪掉後 reflog 找得到。

## What Changes

- 每一行在備註之前多一欄 `own-log=`：只有這個 worktree 自己的紀錄走得到的 commit 數；clone 寫 `-`，讀不到寫 `?`。
- `worktree-isolation.md` 改成正確的說法。

## Non-Goals

- 不替那些 commit 建 ref，也不改 `idd-worktree.sh cleanup` 的條件。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-worktree-isolation`

## Impact

- Affected specs: `idd-worktree-isolation`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/workdirs.py`, `plugins/issue-driven-dev/scripts/idd-workdirs.py`, `plugins/issue-driven-dev/scripts/idd-clone.py`, `plugins/issue-driven-dev/references/worktree-isolation.md`, `plugins/issue-driven-dev/scripts/tests/idd-workdirs/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
