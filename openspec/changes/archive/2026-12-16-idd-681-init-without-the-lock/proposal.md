## Problem

Left over from the verify of #670. When a session has lost REST_ROOT and the lock file of its run cannot be opened, close-stage.py init exits 3, which Step 0.7 of a run that names its issue takes for "no run state, go on": the pipeline then works in the directory of a rest run that has not ended. Two exceptions of the code (that one, and a lock held by a new run) are not in the text that says which code init gives, the text does not say that a run that was silent for 24 hours counts as not ended there, and the rows that go on in one Example are checked for init only.

## Root Cause

A lock that is held and a lock that cannot be opened both mean that the holder of the run cannot be checked, and init gave them different codes.

## Proposed Solution

Without a token, init exits 4 at the place of a rest run whose lock cannot be opened, as it does when the lock is held. With a token it keeps 3: a rest run then records the issue as stopped. The requirement says so and names the two other cases. The rows that go on check gate, reset, place and run as well.

## Non-Goals

- The regressions that the token matrix does not see (record changing another attempt, report printing no report, gate not looking at who wrote a report or whether it is hidden, run not comparing the head with the verified commit) are checked by the scenarios of those commands, and not again in the matrix.

## Success Criteria

- A run that lost its variables does not go on in the directory of a rest run that has not ended, whatever keeps the lock from being taken.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
