**GitHub-side tracker**: #836

## Why

The review of PR #860 found three ways `idd-clone.py cleanup` could delete what exists nowhere else. The local checks ran once, before the queries of origin, and nothing was read again before the delete: a file or a commit written in the clone meanwhile went with the folder. The fetch before the check pruned origin's remote-tracking refs, and with `fetch.pruneTags` it can prune a tag that names the only copy of a commit (git 2.55 does not apply it to the explicit refspec the helper passed; other versions may). And every file git ignores counted as disposable, the correction archive of `/idd-edit --correct` under `.claude/.idd/` included.

## What Changes

- cleanup takes the clone's tree lock for itself and holds it until the folder is gone or kept.
- The fetch writes only into a namespace of the run, with pruning and tag following off, and the namespace is removed afterwards; origin's refs that are on this machine decide.
- HEAD, the refs, the stash, the index, `git status` and what is under `.claude/.idd` are read again after the queries of origin; any difference keeps the folder.
- Under `.claude/`, a closed list of what may go with the folder; everything else IDD keeps there keeps it.

## Non-Goals

- Ignored files outside `.claude/` (build output) still go with the folder.
- Commits that only the reflog reaches are still not looked at.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `concurrent-session-tree-lock`: requirement "The clone of an issue is removed only when nothing in it would be lost", see delta.

## Impact

- `scripts/idd-clone.py`, `references/worktree-isolation.md`, the `idd-clone-cleanup` suite.
