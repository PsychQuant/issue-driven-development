## MODIFIED Requirements

### Requirement: Evidence kinds SHALL be a closed list and SHALL NOT include content similarity

The helper SHALL report only these kinds of evidence, and no other. A PR or branch SHALL NOT be reported because its content resembles the issue; it SHALL be reported only when it references the issue, or the issue names it, in one of the ways below.

- **E1**: an open PR whose body has a line, outside a fenced code block, that starts with `Refs`, `Closes`, `Fixes` or `Resolves` (any letter case, optionally followed by a colon) and contains `#N`, where the PR was created no earlier than the issue.
- **E2**: an open PR whose body contains `#N`, which is not E1, and which was created no earlier than the issue.
- **E3**: a merged PR that satisfies E1 for an issue that is still OPEN.
- **E4**: a remote branch named `idd/N` or `idd/N-*` that is not a stale merged leftover; or a branch of that name that exists only in the clone, is no stale merged leftover and has a commit that is not on the default branch. The second form carries `"local": true` and is what a run leaves that stopped before its push.
- **E6**: a commit that is not on the default branch and whose message contains `Refs #N`, on a branch that is not a stale merged leftover.
- **E7**: an open PR of the issue's repository that is not E1 and that the issue's own body names on a line `**PR**:` (a list marker before it and a full-width colon are allowed) below the heading `## Current Status`, outside a fenced code block and before the next `#` or `##` heading. The PR is named by `#P`, by `OWNER/REPO#P` of that repository or by its address there, and in no other form. It is reported whenever it was created, also before the issue. The entry carries `trusted`: `true` when the issue's author has the association OWNER, MEMBER or COLLABORATOR, else `false`, because anyone can open an issue and edit its body. The association SHALL be asked for only when such a PR was found; when it cannot be read, `trusted` is `false` and the lookup of that issue counts as failed.

`#N` SHALL match only when the character before `#` is not one of `A-Za-z0-9_/-` and the character after the digits is not a digit, so that `codex-pro#7`, `owner/repo#7` and `#70` do not match `#7`.

Judging existing work by likeness is a permanent non-goal, not a gap to close later: a PR that never references the issue, and that the issue does not name, SHALL NOT be reported because its content resembles the issue or because it changes the same files, neither as evidence nor as context, since that gives false alarms and the judgement belongs to a person, who writes it in the Diagnosis.

#### Scenario: A PR that only mentions the issue

- **GIVEN** an open PR whose body lists `#265` under "Recorded, not changed" and has no line starting with `Refs`, `Closes`, `Fixes` or `Resolves` that contains `#265`
- **WHEN** the helper is called for 265
- **THEN** the PR SHALL be reported as E2
- **AND** the verdict SHALL NOT be `blocked` because of it

#### Scenario: A PR that declares the issue

- **GIVEN** an open PR created after issue 258 whose body has the line `Refs #258`
- **WHEN** the helper is called for 258
- **THEN** the PR SHALL be reported as E1

#### Scenario: A declaration inside a fenced code block

- **GIVEN** an open PR whose only `Closes #42` appears inside a fenced code block
- **WHEN** the helper is called for 42
- **THEN** it SHALL NOT be reported as E1

#### Scenario: A cross-repository reference

- **GIVEN** an open PR whose body has the line `Refs codex-pro#7`
- **WHEN** the helper is called for 7
- **THEN** the PR SHALL NOT be reported

#### Scenario: A PR older than the issue

- **GIVEN** a PR whose body has `Refs #50` but whose creation time is earlier than issue 50's
- **WHEN** the helper is called for 50
- **THEN** the PR SHALL NOT be reported as E1 or as E2

#### Scenario: A branch with another prefix

- **GIVEN** a remote branch `codex/119-124-install-contract` whose commits carry no `Refs #124`
- **WHEN** the helper is called for 124
- **THEN** the branch SHALL NOT be reported

##### Example: a branch that was never pushed is resumed

| branch in the clone, not on origin | verdict for its issue |
| --- | --- |
| `idd/701-stopped`, with a commit | `resume`, one E4 with `"local": true` |
| `idd/702-empty`, at the tip of the default branch | `clear` |
| `idd/703-done`, at the head commit of a merged PR | `clear` |

- **GIVEN** the branch of the row
- **WHEN** the helper is called for its issue
- **THEN** it answers as the row says; after the first is pushed it is reported once, as the remote branch

#### Scenario: The issue's Current Status names an open PR

- **GIVEN** an open PR whose body does not mention issue 387, and issue 387, by the repository's owner, whose `## Current Status` has the line `**PR**: #327`
- **WHEN** the helper is called for 387
- **THEN** PR 327 SHALL be reported as E7
- **AND** the verdict SHALL be `blocked`

##### Example: an open PR named in Current Status

PR 327 is open on the branch `idd/266-scan` and older than issue 387; 328 is open on `idd/387-scan`; 329 is open with the line `Refs #387`; 330 is merged.

| Current Status of issue 387 | issue's author | verdict and evidence |
| --- | --- | --- |
| `**PR**: #327`, also with text after it, as a list item, with `：`, as `test/repo#327` or as the PR's address in `test/repo` | OWNER, MEMBER, COLLABORATOR | `blocked`, E7 |
| `**PR**: #327` | NONE, CONTRIBUTOR | `clear`, E7 with `trusted` `false` |
| `**PR**: #327` | cannot be read | `unknown`, E7 with `trusted` `false` |
| `**PR**: #328` | OWNER | `resume`, E7 |
| `**PR**: #329` | OWNER | `blocked`, E1 alone |
| `**PR**: #330`; `**PR**: other/repo#327`; `**PRs**: #327`; `the PR is #327` | OWNER | `clear`, none |
| no such line there; `**PR**: #327` above it, below a later `##` heading, below a quoted heading or in a fence | OWNER | `clear`, none |
