## MODIFIED Requirements

### Requirement: Reviewers are told what earlier rounds settled

From the second round on, the reviewers SHALL get a list of the earlier rounds that `scripts/verify-round.py history` builds from comments on the issue and the pull request: the verify reports, the plans of the fix rounds (`## Implementation Plan (fix round <k>)`) and the Decision comments, each by an account with write access; a pointer `## Verify (via PR #P)` on an issue adds the comments of that pull request. The rounds are ordered by the commits they reviewed, not by when the reports were posted. A report counts as an earlier round only when the head it reviewed is an ancestor of the head under review, is not that head, and is not already in the base; of two reports on one head the later counts. The list is data between two markers with a token of the run; the rules for using it are in the prompt. The coordinator SHALL NOT write the list from memory.

Each row SHALL carry exactly one of three marks, and no other: `fix claimed` for a Blocking or In-scope fix row when commits follow that round, with those commits named; `left out of this issue` for a Follow-up row below HIGH; `open` for every other row, so a row the coordinator rejected and a serious row it filed for later are open. A reviewer SHALL check a claimed fix and report the item again when it is not fixed, SHALL NOT report again an item that was left out or that a quoted Decision settles unless the diff contradicts it, and reports everything else as usual.

When the comments cannot be read, the round SHALL go on without the list, and the report SHALL say that the rounds were not checked.

#### Scenario: A fix that did not work

- **GIVEN** round 1 reported a HIGH Blocking row and a commit followed
- **WHEN** round 2 starts
- **THEN** the reviewers read the row as a claim to check, with that commit, and report it again when the defect is still there

##### Example: what the reviewers are told about earlier rounds

| On GitHub | In the list |
| --- | --- |
| a HIGH Blocking row, a commit after the round | `fix claimed`, with the commit |
| a LOW Follow-up row | `left out of this issue` |
| a HIGH Follow-up row | `open` |
| a MEDIUM Rejected row | `open` |
| the plan of fix round 1, a Decision comment | quoted |
| a report on another attempt, a report on a commit this clone does not have | not there |
| a report by an account without write access, an ordinary comment | not there |

##### Example: which earlier rounds count, and in what order

| On GitHub | Rounds |
| --- | --- |
| a report on A, one on B, then the report on A posted again | A, then B |
| only a pointer on the issue, the report on the pull request | the report on the pull request |
