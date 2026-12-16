## Problem

Verify round 3 of #669, #668, #666, #673 and #681: a file in the place of the state folder of a run was read as a run that ended; a run that names its issue went on without a record of its own when init failed after the settling; settle-merge took a token that is not the run's for an unsettled result when the lock could not be opened; run went on without looking at a result that another command had written meanwhile; two headings of the premise, one of them indented, counted as one; a premise that is gone was looked at before the implementation only, by a step the model runs, and not before the merge; and one sentence still handed a close that could not be taken over to the session that stopped.

## Root Cause

Each is a case next to one that rounds 1 and 2 settled.

## Proposed Solution

ENOTDIR is "cannot be looked at". The block of Step 0.7 stops when the init after the settling fails. settle-merge reads the one decision without the lock when the lock cannot be taken, as init does. run stops when the result changed, and, for an issue of a rest run, when the premise does not score 1 to 3. Headings are read as GitHub draws them.

## Non-Goals

- What is filed as #761.

## Success Criteria

- None of the cases above goes on.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/scripts/lib/reststate.py
  - Modified: plugins/issue-driven-dev/scripts/lib/intent.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
