## Problem

Verify round 2 of #669, #668, #666, #673 and #681 found that two fixes of round 1 were not whole. settle-merge looked at the result again before it removed one, but not before it wrote a merged one over it, nor at the run whose branch setting it wrote back. And step 4 of the rest mode of the skill still sent every init that fails to the record, so that a session that had taken the run over skipped the settling the new block of Step 0.7 does. Smaller: the report blamed the stopped session when the close could not be taken over; a score that stands in or after a code block counted; and init without a token exited 4 in a directory the run there had not handed out.

## Root Cause

The check under the lock was added to one of two paths that write, and the rule of the exit code stands in two places of the skill and one of the requirements.

## Proposed Solution

One function writes the settled result, after it compared the result and the run with what was read, under the lock of the issue. The skill and the requirement go by the exit code of the whole block. init reads the one decision who may write also when the lock cannot be opened.

## Non-Goals

- The other commands that write the run of an issue are not changed.

## Success Criteria

- A run that init records while settle-merge reads the pull request is as it was afterwards, whatever GitHub answers.
- No sentence of the skill sends an init that exits 3 to the record before it was settled.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/scripts/lib/intent.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
