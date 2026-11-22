## Why

Verify round 12 of issue #478 (comment 7071156291) found 15 items, 9 of them HIGH. The two classes of round 11 were fixed, and the new items sit on the mechanisms round 11 added: a session that was taken over could still close a merged issue and write in its directory between a token check and the write; a directory was bound to its issue by its mark and its `origin` URL, while the pipeline's git could follow a `core.worktree` or a push URL elsewhere; the paths a state names were not checked against the working tree that holds it; the clone was made by its path, so a folder swapped in during the clone received it; `origin` was read when an issue was handed out, not when the run started; and the existing-work check fetched in the working tree the run was started in, which an explicit tag refspec there lets prune tags.

The maintainer's goal for 2026-11-22 is to run `/idd-all #478` to its end; the round-12 report and a note that sorts the HIGH items of rounds 10 to 12 by who has to act for them to happen (comment 7071220488) are on the issue.

## What Changes

- `start` stores the URL of `origin` at `--cwd`; `next` makes every directory from it. State version 7.
- A directory is bound to its issue by its mark, by the fetch and push URLs git reports for its `origin` (read when it was made), and by git, asked there as the pipeline asks it, taking it for the top of its working tree.
- Every path a run state names must be a path of the run whose working tree holds it; a state copied from another working tree is not used (one decision, in `scripts/lib/reststate.py`, for both helpers).
- `next` records the name of the temporary folder before it makes it, holds the folder of the directories open, makes the temporary folder, the clone and its files in the folders it holds open, and moves the clone to its place with a move that does not replace anything there (`renameatx_np` with `RENAME_EXCL` on macOS, `renameat2` with `RENAME_NOREPLACE` on Linux). No empty folder is made at the place first.
- The existing-work check runs in a repository of its own in the state folder (`rest-check.git`); the starting working tree is not fetched. The pruning settings in the environment are gone.
- The close stage makes each of its writes for an issue of a rest run while it holds the lock of the run, after it checked the token under that lock; a stopped run merges nothing. The result of a merge is written whatever the token is by then, and the session that merged closes the issue.
- The skill: a `here` that exits 1 in the step that records leaves the unattended marker; the stop table has a row for a `here` that fails on the current directory; no `here` runs between the close stage and `/idd-close`.
- `report` deletes the state only after its output was flushed, and names each issue once.
- Text: `docs/workflows.md` points at the read-only `rest-queue.py list`, and the CHANGELOG no longer offers `--review` in a rest working tree.
- Tests: the listing of the starting working tree covers every file of its git directory and every ref, and allows no new tag; the lock test writes its file while the first `next` holds the lock.

## Non-Goals

- A shell that is reset between two tool calls of one phase (accepted as a known limitation, comment 7069013462).
- A process that changes the git configuration of a directory in ways other than those named in the binding (`include.path`, hooks, `insteadOf`): whether rest mode has to guard against a process that changes a directory on purpose is a question for the maintainer (comment 7071220488).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`: the start of a run, the report, the loop of the skill, the review flag and the close stage, the directory of an issue, the starting working tree, and the lock.

## Impact

- `plugins/issue-driven-dev/scripts/rest-queue.py`
- `plugins/issue-driven-dev/scripts/close-stage.py`
- `plugins/issue-driven-dev/scripts/lib/reststate.py`
- `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
- `plugins/issue-driven-dev/scripts/tests/rest-queue/`, `rest-queue-sweep/`, `close-stage/`
- `docs/workflows.md`, `plugins/issue-driven-dev/CHANGELOG.md`, `references/working-tree-writers.md`
