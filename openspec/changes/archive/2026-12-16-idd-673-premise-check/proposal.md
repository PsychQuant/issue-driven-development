## Problem

A rest run takes every open issue that is left as worth doing. Whether an old issue still is depends on its premise, and no label and no Complexity says whether that still holds, so an issue that was solved or replaced meanwhile is implemented.

## Root Cause

Nothing asks the question. The diagnosis reads the code and the history that answer it, and does not write the answer down.

## Proposed Solution

idd-diagnose judges the premise on a six-point scale when it diagnoses the issue, with its evidence, and writes it into the Diagnosis (the maintainer's decision of 2026-12-09: the model judges, at that time). rest-queue.py recheck, which runs between the diagnosis and the implementation, reads the score and lets only 1 to 3 go on; the others are recorded and listed in the report for a person.

## Non-Goals

- A run that names its issue is not stopped by the score.
- No issue is closed or labelled because of it.
- The classification before the hand-out does not look at the score: an issue is diagnosed again when it is run.

## Success Criteria

- An issue whose premise the diagnosis finds gone, or cannot confirm, is not implemented by a rest run and is in its report with the reason.
- A Diagnosis that does not say is not taken for one that says the premise holds.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/lib/intent.py
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/fake-gh.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/scenario.py
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
