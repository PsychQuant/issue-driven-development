## MODIFIED Requirements

### Requirement: Reviewers are told what earlier rounds settled

From the second round on, the reviewers SHALL get a list of the earlier rounds that `scripts/verify-round.py history` builds from comments on the issue and the pull request: the verify reports, the plans of the fix rounds (`## Implementation Plan (fix round <k>)`) and the Decision comments, each by an account with write access; a pointer `## Verify (via PR #P)` on an issue adds the comments of that pull request. The rounds are ordered by the commits they reviewed, not by when the reports were posted. A report counts as an earlier round only when the head it reviewed is an ancestor of the head under review, is not that head, and is not already in the base; of two reports on one head the later counts. The list is data between two markers with a token of the run; the rules for using it are in the prompt. The coordinator SHALL NOT write the list from memory.

Each row SHALL carry exactly one of four marks, and no other: `not fixed` for a LOW, INFO or P3 In-scope fix row that the plan of the fix round leaves; `fix claimed` for a Blocking or In-scope fix row no plan leaves, when commits follow that round, with those commits named; `left out of this issue` for a Follow-up row below HIGH; `open` for every other row, so a row the coordinator rejected, a serious row it filed for later, and a Blocking row or an In-scope fix row above LOW that a plan leaves are open. A plan leaves a row with a line `**Not fixed**: row <n>, <reason>`, one row a line, read as GitHub draws it and in no quote and no code block; the list SHALL give the reason beside the row, and a line without a row or without a reason, and what is struck out, changes no mark. The coordinator SHALL copy every `not fixed` row of the last of these rounds into the Findings table of the new report with its severity and its Action, the list SHALL say on that row that it stays in the next report, and `verify-round.py check` SHALL refuse a report GitHub rendered in which one of these rows has no Blocking or In-scope fix row of its own that holds its text: a row of the report stands for one of them, and none is said to be missing when the rows can be given out so that each has one. A plan is about the last verify report before it by an account with write access, whether or not that report counts as an earlier round; of two plans about one report the later counts. A reviewer SHALL check a claimed fix and report the item again when it is not fixed, SHALL NOT report again an item that was left out or that a quoted Decision settles unless the diff contradicts it, SHALL NOT report again a `not fixed` item unless the reason does not hold or the changes after that round made it worse, and reports everything else as usual.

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

#### Scenario: A row left for another issue

- **GIVEN** round 1 reported seven In-scope fix rows, and the plan of the fix round says `**Not fixed**: row 4, goes with o/r#12` about a LOW one
- **WHEN** commits follow and round 2 starts
- **THEN** the reviewers read row 4 as not fixed, with that reason, and the other rows as claims to check

##### Example: what a fix plan says was not fixed

| The plan leaves | In the list |
| --- | --- |
| a LOW In-scope fix row, with a reason | `not fixed`, with the reason |
| a MEDIUM In-scope fix row, or a Blocking row, with a reason | `open`, with the reason |
| a LOW Follow-up row, with a reason | `left out of this issue` |
| a row without a reason, no row number, a line in a quote or a code block, a line or a reason that is struck out | as without the line |
| a row, and a later plan about the same report leaves none | as without the line |
| a row, in a plan by an account without write access | as without the line |
| a row, after a second report | the row of the second report, not of the first; nothing when that report does not count |

##### Example: the next report keeps a row that was not fixed

| Round 1 row 4, LOW, In-scope fix, left by the plan; in the report of round 2 | `check` |
| --- | --- |
| in no row | refused; the reason holds the text of the row |
| in a Follow-up row | refused |
| in an In-scope fix row under another number, with other words around it | can be posted, and the gate counts it |
| in a Blocking row, because a reviewer reported it as worse | no refusal for this row |
| only in a row that already stands for another row left by the plan (the same text twice, or `README.md:12 typo` inside `docs/README.md:12 typo`) | refused; the reason names the one that is missing |
