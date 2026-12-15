## Problem

A rest run decides whether an issue waits for a person before it hands the issue out. A question that the diagnosis writes into the issue comes after that: the run implements the issue, pushes its branch and opens a pull request on a guess, and only the close stage stops, before the merge.

## Root Cause

Nothing reads the issue again between its diagnosis and its implementation; the skill said so on purpose.

## Proposed Solution

rest-queue.py recheck reads the issue in flight again, with the reading of clarity rows the classification and the close stage use. The skill runs it between Phase 2 and Phase 3 and goes on only when it exits 0; otherwise the issue is recorded as stopped with the question, and the next one is run.

## Non-Goals

- A run that names its issue is not changed: the person who named it is there, or the close stage stops the merge.
- Comments by accounts without write access that arrive after the hand-out are still left to the close stage.
- A deferred Layer V record in the Diagnosis comment does not stop the issue here; the close stage stops the merge for it.

## Success Criteria

- An issue whose diagnosis leaves an open clarity row is recorded with the question, with no branch pushed and no pull request.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/fake-gh.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
