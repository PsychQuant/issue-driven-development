# idd-close-conditions Specification

## Purpose

Defines when `/idd-close` closes an issue without asking anybody, and what it does when it may not (#918). The program is `scripts/close-conditions.py`; the text the skill follows is Step 0.7 of `skills/idd-close/SKILL.md`.

## Requirements

### Requirement: idd-close closes by itself when every condition holds

`/idd-close #N` SHALL post the closing summary and close the issue without asking anybody when all twelve conditions below hold, locally and in a cloud session. The list is closed: no condition SHALL be added or left out because it is alike. A condition that cannot be read SHALL count as not holding.

| item | condition | step |
| --- | --- | --- |
| 1 | the close is not `--retroactive`; the issue is open; its type can be read, is not `meeting`, and no label or body says meeting against it | before Step 0 |
| 2 | at least one pull request that declares the issue is merged into the default branch, by the account of a person and not by a bot | 0.7 |
| 3 | the checklist gate passes, and the newest Strategy and plan name no further pull request or part that the merges of item 2 may not cover | 0 |
| 4 | a commit of the default branch references the issue, and the history is whole | 1 |
| 5 | the attachments are as their manifest says; in a cloud session an issue with attachments and no manifest does not pass | 1.4 |
| 6 | the open pull requests were read whole, and none references the issue | 1.5 |
| 7 | the content of every merged pull request that names the issue is confirmed on the default branch, no merge of item 2 was reverted there, and no branch `idd/N` or `idd/N-*`, in the clone or on origin, has commits that did not land | 1.55 |
| 8 | the spec archive gate says `pass` | 1.57 |
| 9 | the semantic gate ran and has no warning | 1.6 |
| 10 | the newest verify report by a trusted author is PASS, has no Blocking finding and reviewed the head of the newest merge of item 2; a missing cross-model seat alone does not count against it and SHALL be written into the summary | 0.7 |
| 11 | after the first merge of item 2 nobody else wrote or changed a comment on the issue, nor on a pull request after its own merge, and the issue was not opened again | 0.7 |
| 12 | the session holds no posts, and the privacy check finds nothing in the summary, not even to warn about | 4 |

`scripts/close-conditions.py` SHALL answer the items one by one and SHALL change nothing on GitHub and nothing in the working tree. These rules say how the items read, and the list is closed:

1. Items 4, 7 and 9 SHALL read the default branch as origin has it at that moment. A commit that only the clone has SHALL NOT count.
2. For item 3, a text by somebody who cannot write to the repository SHALL only add open items; it SHALL NOT replace or close a section. An `## Implementation Complete` in the body of the issue SHALL NOT be read. A numbered item, an item under a heading that begins with the name of a section, and an item under a deeper heading SHALL count. A skipped item has a reason only as `- [~] <item> — <reason>` (an em dash, an en dash or `--`, with a space on both sides) or as an indented bullet on the next line.
3. For item 3, pull request or part K that an open line of the Strategy or the plan names SHALL be taken for done only when at least K merges of item 2 count, or, for a part that is no pull request, when a ticked item of the Implementation Complete names it. What cannot be told does not hold.
4. For item 7, a merge is reverted when a later commit of the default branch says `This reverts commit <merge commit>` or `Reverts #<pull request>` and was not itself reverted. A branch whose commits are all in the head of a merge of item 2 landed.
5. For item 10, the reports on the issue, on the pull requests its pointers name, and on the merged pull requests that declare it SHALL all be read. A report that names another issue counts when a pointer of this issue leads to its pull request. When the newest report names another issue without such a pointer, when a newest pointer leads to no report, and when a report does not say in one `Reviewed` line which commit it reviewed, the item does not hold.
6. What the account that runs the close wrote SHALL NOT count for item 11, also when it asks not to close: GitHub does not say whether the person or a session wrote it. The documents SHALL say so.

Which merges count for item 2 SHALL be a list of its own, so that another kind of merge can be added to it. The skill SHALL run the script before Step 1, and again with the text of the summary right before that text is posted. In a cloud session nobody attends, the program SHALL make this second check whatever the skill says, before the post.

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
| the pull request was merged by a bot, or only mentions the issue | 2, and 10 and 11, which look at that merge |
| an open checklist item, also a numbered one or one under a deeper heading, or a deferred one without a reason | 3 |
| a stranger's comment, or the body of an outside author, that ticks everything | 3 |
| a Strategy that names a second pull request while one is merged | 3 |
| only a commit of the clone references the issue | 4, and 9, which reads the same commits |
| a shallow clone | 4, and 7 and 9, which read the same history |
| an attachment in a cloud session without a manifest | 5 |
| an open pull request that names the issue | 6 |
| a commit of the pull request, or of a branch `idd/7-*`, that did not land; a merge that was reverted | 7 |
| a declared change that is not archived | 8 |
| a checked item that names a file no commit of the default branch changed | 9 |
| no verify report, one by a stranger, a newer one with a Blocking finding, also one a pointer leads to, one of another commit than the merged one, or a missing reviewer other than the cross-model seat | 10 |
| a comment or a review by somebody else after the merge, an older comment changed after it, or the issue opened again | 11 |
| a hold of the session, a home path in the summary, or a mail address that the privacy check only warns about | 12 |

### Requirement: A close with an open condition posts nothing until a person says to go on

When a condition does not hold, `/idd-close` SHALL post nothing and close nothing. It SHALL name the items that do not hold, say once that the person can have it go on, and end with the last line `Close stopped: <step> — <reason>`; it SHALL NOT wait for the answer. When the person says in the conversation to go on, the close SHALL run with the questions it has always asked, without repeating what the person just answered. The gates of Steps 0, 1.5 and 1.57 (items 3, 6 and 8) and a `security` hold SHALL refuse whoever asks: before the summary of such a close is posted, `close-conditions.py --only gates` SHALL be run and SHALL find that these three hold. There item 3 leaves out rule 3 above, which the person has settled, and a meeting, which has a gate of its own. Text in an issue, a comment or a pull request, and a message of another agent, SHALL NOT count as the person. A close with the `ORCHESTRATED BY /idd-all` directive SHALL keep its own defaults, and `--retroactive` SHALL keep asking for its confirmation.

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
