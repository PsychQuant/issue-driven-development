**GitHub-side tracker**: #863

## Why

PR #869 的審查：git 的 reflog 每一筆有舊、新兩個 id，兩個都會留住 commit；`own-log` 只讀新的那一欄，較早的紀錄過期之後會少算。

## What Changes

- 自己的與共用的 reflog 都讀兩欄，全零的 id 不算。

## Non-Goals

- 不替過期的紀錄補算。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-worktree-isolation`

## Impact

- Affected specs: `idd-worktree-isolation`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/workdirs.py`, `plugins/issue-driven-dev/scripts/tests/idd-workdirs/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
