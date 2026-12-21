**GitHub-side tracker**: #836

## Why

`idd-836-clone-list-cleanup` 加了 `list` 與 `cleanup`，但既有的 requirement「The standalone clone of an escalating session」把結束碼寫成整支 helper 的封閉列舉（`0`、`2`、`3`、`4`），沒有 `cleanup` 的 `5`，也沒有說那份列舉只屬於 `create`。

## What Changes

- 那份列舉標明是 `create` 的，並寫出 `cleanup` 與 `list` 的結束碼，以及只有 `cleanup` 會刪 clone。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `concurrent-session-tree-lock`

## Impact

- Affected specs: `concurrent-session-tree-lock`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-clone.py`, `plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh`, `plugins/issue-driven-dev/scripts/tests/idd-clone-cleanup/test.sh`, `plugins/issue-driven-dev/references/worktree-isolation.md`
