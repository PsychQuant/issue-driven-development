## Problem

Verify round 1 of #669, #668, #666, #673 and #681 (one pull request) found two defects. A session that took a rest run over and resumed the issue from the start of its pipeline got an init that exits 3, and Step 0.7 settled nothing in rest mode: the merge of the session that stopped was closed by nobody, which is the failure #668 reports. And settle-merge removed the result of a pending merge after it had read the pull request, without looking whether another close stage had written a merged result meanwhile. The rest are smaller: the branch was not kept over a merge that was answered to the same caller before, a reset that exits 4 in Step 0.7 was not looked at, two sentences of the requirements contradicted each other, and some rows of the Examples were not checked as they are written.

## Root Cause

Step 0.7 was written for a run that names its issue, and the skill resumes a rest issue in two ways. The read of GitHub stood between looking at the result and removing it.

## Proposed Solution

Step 0.7 settles in rest mode as well, with the token of the run. Every write of a result holds the lock of the issue, and settle-merge looks at the result again under that lock before it removes it. The premise step of idd-diagnose stands before the step that posts the report.

## Non-Goals

- The removal of a result that run itself makes is not changed.

## Success Criteria

- After a take-over, the block of Step 0.7 answers closes true for a merge that the stopped session had claimed.
- A merged result written while settle-merge reads the pull request is still there afterwards.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py
  - Modified: plugins/issue-driven-dev/scripts/lib/reststate.py
  - Modified: plugins/issue-driven-dev/scripts/lib/intent.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
