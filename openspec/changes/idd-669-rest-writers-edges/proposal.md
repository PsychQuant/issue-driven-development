## Problem

Two gaps in who may write during a rest run (verify round 18 of #478, items 5 and 6). close-stage.py push checks the token and the directory, not whether the issue is still being worked on: after record or stop it pushes the branch and opens the pull request. And a state folder that cannot be searched reads as "nothing is there", so commands without a token go on as after a run that ended, in a directory that run still holds. The third item (push without --rest-token exits 64) was fixed in PR #734; three small remarks of its review are handled here.

## Root Cause

push asks only whose directory it is (the decision of every writer, which keeps recorded directories the run's on purpose). The state was looked for with os.path.lexists, which answers false both when nothing is there and when the path cannot be looked at.

## Proposed Solution

- push also requires, under the lock, that the run has the issue in flight in this directory and was not stopped; otherwise exit 3, nothing pushed, no pull request opened or changed.
- reststate tells "absent" from "cannot be looked at"; the second is an owner that cannot be read, and every writer is refused with a reason that says so.
- The usage text of push shows --rest-token as optional with its exit code; tests for the reason line and for both options left out.

## Non-Goals

- Recorded directories stay the run's for every other writer.

## Success Criteria

- The new Examples hold; each test fails before the change.
- rest-queue, rest-queue-sweep, close-stage and spec-change pass.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/scripts/lib/reststate.py
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
