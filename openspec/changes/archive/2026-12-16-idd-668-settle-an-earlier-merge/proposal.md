## Problem

1. A close stage merged, wrote to whom it answered the merge, and stopped before the issue was closed. After a take-over, run answers the new session that the close belongs to the session that stopped, so nobody closes the issue.
2. A run that names its issue goes on after close-stage.py init exits 3. When init kept the run and the result of an earlier call, the close stage later reads that run and merges and deletes the branch by the flags of the earlier call, not of this one.

## Root Cause

The result records who was given the close, and nothing reads whether the close happened. Step 0.7 takes every failed init as "no run state is there", which is not so when init kept one on purpose.

## Proposed Solution

close-stage.py settle-merge settles what an earlier close stage left and merges nothing. It hands the close of a merge to the session that holds the token of the run when GitHub reads the issue as open. Step 0.7 of a run that names its issue calls it after an init that exits 3, and records its own run before it goes on; it stops when an earlier record cannot be replaced. When either call says to keep the branch, it is kept.

## Non-Goals

- It does not find out whether the earlier session is still running: a person makes sure of that before a take-over, as before. If it is, both can write a closing summary.
- A direct-commit push that was interrupted is not settled here.

## Success Criteria

- After a claim is written and before the issue is closed, the session that took the run over gets closes true, and the earlier token is refused.
- A run that names its issue never merges or deletes a branch by the flags of an earlier call.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
