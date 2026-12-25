## ADDED Requirements

### Requirement: Proposed corrections that nobody dealt with are listed at close

Before it publishes the closing summary, `idd-close` SHALL run `scripts/open-corrections.py --repo <repository> --issue N` and SHALL show what it prints. The step SHALL NOT ask, SHALL NOT stop the close and is no gate; an orchestrated close runs it and lists the lines in its output. The closing summary SHALL carry one line for each proposal the script calls open, `- 待處理：<target> <section> — <link>`, and one for each it calls not known, `- 不知道：<target> <section> — <link>`, which SHALL NOT be written as 待處理; when the row names no target, the text of its Target and Section cells stands there. When the user says that a proposal is not taken, its line is `- 不採用：<target> <section> — <reason>` instead.

A proposal is a row of the first table below a heading `Proposed Corrections`, outside a fenced code block (a table after it is replacement text), in a comment by an OWNER, MEMBER or COLLABORATOR on the issue or on a pull request that a `## Verify (via PR #P)` comment of the issue points at (the first five; a `## Verify (via …)` comment that names no pull request SHALL be said to be not followed). The same target and section listed again is one proposal, the newest. Its Section cell SHALL be read as a heading, as several headings with `、` between them, or as the whole text; only an empty cell, `（整則）` and `whole-comment` mean the whole text, and no other wording SHALL be taken for it. Because the comment that holds the table is not edited afterwards, the state SHALL NOT be written into it; it is read from what happened later, and only these four states exist:

- **applied**: each section the row names (or the whole text), in the target as it is now, holds the marker of an `/idd-edit --correct` made after the proposal, and the target's author has one of the three associations; or an errata comment for that target was posted after the proposal by such an account; or, for a proposal about the text of the issue, a correction comment (`/idd-comment --type correction`) on that issue was.
- **declined**: a comment by such an account, posted after the proposal, has the line `- 不採用：<target> <section> — <reason>`.
- **not known**: the target is neither the body of the issue nor a comment that was read, or the row names no target; or its Section cell is neither a heading nor the whole text, or names a heading that the target does not have.
- **open**: every other one.

Two limits follow. The marker of a correction of a whole comment stands at the end of the comment, so it does not settle a proposal for one section of it. An errata or a correction comment names no section, so one settles every earlier proposal for its target.

The script SHALL print the Target and Section cells and the address of the comment, and no other text of a table. What could not be read SHALL be said and SHALL NOT be printed as "none".

#### Scenario: an issue is closed with a correction nobody applied

- **GIVEN** an unattended verify that listed a correction of `### Root Cause` in the Diagnosis, and nobody applied it
- **WHEN** `/idd-close` runs
- **THEN** the proposal is listed as open, the closing summary has a line for it, and the close goes on

##### Example: the state of a proposed correction

The proposal is `comment:10`, `### Root Cause`, of 10:00 on 2026-10-02.

| What followed | State |
| --- | --- |
| nothing | open |
| the section holds a correction marker of 11:00 on that day | applied |
| the section holds a marker of 09:00; another section holds one of 11:00; the marker is in a code fence; the target is by an account that cannot write | open |
| an errata comment for `comment:10`, by an account that can write | applied |
| an errata comment for another comment, or by an account that cannot write | open |
| the line `- 不採用：comment:10 ### Root Cause — <reason>` by an account that can write | declined |
| that line for another section, without the section, by an account that cannot write, or from before the proposal | open |
| the row names a comment that is not on this issue, another issue, or no target | not known |
| the Section cell is `Root Cause / Analysis`, `「### Root Cause」` or a heading the comment does not have, whatever markers there are | not known |
| the row names two headings, and a marker of 11:00 is in both; in one of them | applied; open |
| the Section cell is empty, `（整則）` or `whole-comment`, and a marker of 11:00 is anywhere in the comment | applied |
| the row names `issue:5`, `## Expected`, and a correction comment on issue 5 by an account that can write follows | applied |
