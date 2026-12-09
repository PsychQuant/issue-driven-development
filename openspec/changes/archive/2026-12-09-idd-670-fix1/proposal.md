## Problem

The first verify round of #670 found that the sentence the change idd-670-step07-and-matrix wrote into the requirement "idd-all runs rest mode as a loop over the single-issue pipeline", and the sentence before it, say that init gives code 4 in the directory of an issue whatever its other options are. That holds only while the rest run that made the directory has not ended and init is not given the token of that run. The Example "a run that names the issue goes on in a directory a run left" says the opposite for a run that ended.

The same round found that the Example "a session that was taken over writes nothing, whatever became of the run" says the verify report is posted after start, while gate reads the reports since the init of the issue; that it does not say what init does in the row of a run quiet for 24 hours, so the test accepts any error there; and that its test checks only the number of rounds gate wrote and only the status of the result run wrote.

## Root Cause

The replaced sentence was written from the case Step 0.7 meets (no rest root, no token, a run that has not ended) and stated without that condition. The outcomes of gate and run were stated without the values that identify the round and the pull request.

## Proposed Solution

- Requirement "idd-all runs rest mode as a loop over the single-issue pipeline": state the condition of code 4 (the directory a rest run that has not ended made for the issue, and no token of that run given), and say that the exit code tells whether the directory is held; after the run ended, an init without a token goes on as in a run that names the issue.
- Requirement "The commands of one rest run do not overlap", Example "a session that was taken over writes nothing, whatever became of the run": the report is posted after the init of #5; in the last row init writes nothing and says the run does not have #5 in flight; gate records one round, of the commit and the report it was given; run records pull request 9, the verified commit and the merge commit GitHub reports.
- Tests of that Example check those values; the fake gh of the rest-queue suite checks the braces of a GraphQL query before it answers whether a report is hidden.

## Non-Goals

- No change to close-stage.py or the skill. That init exits 3, not 4, when the lock file of the run cannot be opened is left as it is; making that case fail closed is a follow-up.
- The rows of the Example "a run that names the issue goes on in a directory a run left" that go on still check only init (the residue named in the diagnosis of #670).

## Success Criteria

- The requirement text agrees with every row of the two Examples named above.
- In the rest-queue suite, a gate that records another commit or report, a run that records another pull request, and a GraphQL query with unbalanced braces each fail a check of the token table.
- rest-queue, rest-queue-sweep and spec-change pass.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/fake-gh.py
