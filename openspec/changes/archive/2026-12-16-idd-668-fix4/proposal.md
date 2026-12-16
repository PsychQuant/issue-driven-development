## Problem

Verify round 4 of #669, #668, #666, #673 and #681: the close stage read the premise score before its wait for CI, which can last minutes, so a Diagnosis changed meanwhile did not stop the merge; run wrote a merge it found over a result another command had written meanwhile; a second Premise heading with more than one space after ### was not counted; and two sentences of the requirement still handed every close of another session back to that session.

## Root Cause

Cases next to those rounds 1 to 3 settled.

## Proposed Solution

The score is read again from the comments read after the wait. run writes a merge it found only over the result it read, under the lock of the issue. Headings are matched with any run of white space. The two sentences say what rest mode does.

## Non-Goals

- What is filed as #761.

## Success Criteria

- A change of the score during the wait for CI stops the merge.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/scripts/lib/intent.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
