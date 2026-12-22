**GitHub-side tracker**: #865

## Why

`scripts/idd-worktree.sh` 把 `git worktree list` 的第一筆當成主工作樹。repo 是別的 repo 的 submodule 時，第一筆是 git 目錄，所以 `cleanup` 永遠找不到 worktree，`create` 把工作樹建在 `.git/modules/<名稱>/` 裡。

## What Changes

- 新增 `scripts/lib/mainworktree.py`，只有它回答「主工作樹在哪」；`idd-worktree.sh`、`idd-workdirs.py`、`idd-clone.py`、`rest-queue.py` 都問它。
- 沒有可靠的答案（bare repo 的 linked worktree 等）時停下並說明，不退回 git 目錄。

## Non-Goals

- `spec-change.py` 有自己的判斷（submodule 時不猜 key），行為不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-worktree-isolation`

## Impact

- Affected specs: `idd-worktree-isolation`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/mainworktree.py`
  - Modified: `plugins/issue-driven-dev/scripts/idd-worktree.sh`, `plugins/issue-driven-dev/scripts/lib/workdirs.py`, `plugins/issue-driven-dev/scripts/idd-clone.py`, `plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
