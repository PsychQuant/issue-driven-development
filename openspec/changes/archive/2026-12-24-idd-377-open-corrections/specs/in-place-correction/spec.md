## ADDED Requirements

### Requirement: Proposed corrections that nobody dealt with are listed at close

Before it publishes the closing summary, `idd-close` SHALL run `scripts/open-corrections.py --repo <repository> --issue N` and SHALL show what it prints. The step SHALL NOT ask, SHALL NOT stop the close and is no gate; an orchestrated close runs it and lists the lines in its output. For each proposal the script calls open or not known, the closing summary SHALL carry one line, `- 待處理：<target> <section> — <link>`, or `- 不採用：<target> <section> — <reason>` when the user says that the proposal is not taken.

A proposal is a row of a table below a heading `Proposed Corrections`, outside a fenced code block, in a comment by an OWNER, MEMBER or COLLABORATOR on the issue or on a pull request that a `## Verify (via PR #P)` comment of the issue points at (the first five). The same target and section listed again is one proposal, the newest. Because the comment that holds the table is not edited afterwards, the state SHALL NOT be written into it; it is read from what happened later, and only these four states exist:

- **applied**: the section the row names (the whole text when it names no heading), in the target as it is now, holds the marker of an `/idd-edit --correct` made after the proposal, and the target's author has one of the three associations; or an errata comment for that target was posted after the proposal by such an account.
- **declined**: a comment by such an account, posted after the proposal, has the line `- 不採用：<target> <section> — <reason>`.
- **not known**: the target is neither the body of the issue nor a comment that was read, or the row names no target.
- **open**: every other one.

The script SHALL print the target, the section heading and the address of the comment, and no other text of a table. What could not be read SHALL be said and SHALL NOT be printed as "none".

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
