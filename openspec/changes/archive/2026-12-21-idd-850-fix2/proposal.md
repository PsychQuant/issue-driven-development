**GitHub-side tracker**: #850

## Why

The review of PR #860 found that the list gave every standalone clone the pull request of the main repository's branch with the same name, also a clone of another repository.

## What Changes

- `scripts/lib/workdirs.py`: a standalone clone whose `origin` is another repository, or cannot be read, gets `pr=unknown` instead of the pull request of a branch with the same name in the repository the list was read from.

## Non-Goals

- Nothing else of the requirement changes.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-worktree-isolation`: requirement "Every working folder of a repository can be listed", see delta.

## Impact

- `scripts/lib/workdirs.py` 的 `listing`、`repo_key`、`origin_key`, and its suite.
