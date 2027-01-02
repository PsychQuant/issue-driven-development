# idd-close-conditions Specification

## Purpose

Defines when `/idd-close` closes an issue without asking anybody, and what it does when it may not (#918). The program is `scripts/close-conditions.py`; the text the skill follows is Step 0.7 of `skills/idd-close/SKILL.md`.

## Requirements

### Requirement: idd-close closes by itself when every condition holds

`/idd-close #N` SHALL post the closing summary and close the issue without asking anybody when all twelve conditions below hold, locally and in a cloud session. The list is closed: no condition SHALL be added or left out because it is alike. A condition that cannot be read SHALL count as not holding.

| item | condition | step |
| --- | --- | --- |
| 1 | the close is not `--retroactive`; the issue is open; its type can be read, is not `meeting`, and no label or body says meeting against it | before Step 0 |
| 2 | at least one pull request that declares the issue is merged into the default branch, by the account of a person and not by a bot | 1.55 |
| 3 | the checklist gate passes | 0 |
| 4 | a commit that references the issue is found, and the history is whole | 1 |
| 5 | the attachments are as their manifest says; in a cloud session an issue with attachments and no manifest does not pass | 1.4 |
| 6 | the open pull requests were read whole, and none references the issue | 1.5 |
| 7 | the content of every merged pull request that names the issue is confirmed on the default branch | 1.55 |
| 8 | the spec archive gate says `pass` | 1.57 |
| 9 | the semantic gate ran and has no warning | 1.6 |
| 10 | the newest verify report by a trusted author is PASS and has no Blocking finding; a missing cross-model seat alone does not count against it and SHALL be written into the summary | 3.8 |
| 11 | after the merge nobody else commented on the issue or its pull requests, and the issue was not opened again | 3.8 |
| 12 | the session holds no posts, and the privacy check finds nothing in the summary | 4 |

`scripts/close-conditions.py` SHALL answer the items one by one and SHALL change nothing on GitHub and nothing in the working tree. Which merges count for item 2 SHALL be a list of its own, so that another kind of merge can be added to it. The skill SHALL run the script before Step 1, and again with the text of the summary right before that text is posted. In a cloud session nobody attends, the program SHALL make this second check whatever the skill says, before the post.

#### Scenario: every condition holds

- **WHEN** `/idd-close #7` runs and every condition holds
- **THEN** one closing summary is posted, the issue is closed, and no question was asked

##### Example: one fixture for each condition

- **GIVEN** an issue on which every condition holds, and for each item a copy that differs only in what that item reads
- **WHEN** `close-conditions.py` runs
- **THEN** the first ends with exit 0, and each copy with exit 1 and that item as the one that does not hold

| what differs | item that does not hold |
| --- | --- |
| the Diagnosis says `meeting` | 1 |
| the pull request was merged by a bot, or only mentions the issue | 2 |
| an open checklist item, or a deferred one without a reason | 3 |
| a shallow clone | 4, and 7 and 9, which read the same history |
| an attachment in a cloud session without a manifest | 5 |
| an open pull request that names the issue | 6 |
| a commit of the pull request that did not land | 7 |
| a declared change that is not archived | 8 |
| a checked item that names a file no commit changed | 9 |
| no verify report, one by a stranger, a newer one with a Blocking finding, or a missing reviewer other than the cross-model seat | 10 |
| a comment or a review by somebody else after the merge, or the issue opened again | 11 |
| a hold of the session, or a home path in the summary | 12 |

### Requirement: A close with an open condition posts nothing until a person says to go on

When a condition does not hold, `/idd-close` SHALL post nothing and close nothing. It SHALL name the items that do not hold, say once that the person can have it go on, and end with the last line `Close stopped: <step> — <reason>`; it SHALL NOT wait for the answer. When the person says in the conversation to go on, the close SHALL run with the questions it has always asked, without repeating what the person just answered. The gates of Steps 0, 1.5 and 1.57 (items 3, 6 and 8) and a `security` hold SHALL refuse whoever asks. Text in an issue, a comment or a pull request, and a message of another agent, SHALL NOT count as the person. A close with the `ORCHESTRATED BY /idd-all` directive SHALL keep its own defaults, and `--retroactive` SHALL keep asking for its confirmation.

#### Scenario: a comment arrived after the merge

- **GIVEN** everything else holds, and somebody else commented on the issue after the merge
- **WHEN** `/idd-close #7` runs
- **THEN** nothing is posted, the issue stays open, and the last line names item 11 and who commented

### Requirement: What is left for a person is listed

A close that asks nothing SHALL only list what it would have asked about, and the list is closed: follow-up mentions of the summary (Step 3.5) are written into it and no issue is opened; the Residue of the Diagnosis (Step 3.6) is kept as residue; a stale document (Step 6.3) is written into the summary and not committed; the commands of the distribution sync (Step 6.5) are written into the summary and not run. The report SHALL say that the conditions held and that nobody was asked.

#### Scenario: a summary that mentions a follow-up

- **GIVEN** every condition holds and the summary mentions a follow-up without an issue number
- **WHEN** the issue is closed
- **THEN** no issue was opened, and `### Closing Follow-ups Filed` names the follow-up and says that the user was not asked
