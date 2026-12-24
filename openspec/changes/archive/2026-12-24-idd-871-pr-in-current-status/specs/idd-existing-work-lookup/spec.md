## MODIFIED Requirements

### Requirement: Evidence kinds SHALL be a closed list and SHALL NOT include content similarity

The helper SHALL report only these kinds of evidence, and no other. A PR or branch SHALL NOT be reported because its content resembles the issue; it SHALL be reported only when it references the issue, or the issue names it, in one of the ways below.

- **E1**: an open PR whose body has a line, outside a fenced code block, that starts with `Refs`, `Closes`, `Fixes` or `Resolves` (any letter case, optionally followed by a colon) and contains `#N`, where the PR was created no earlier than the issue.
- **E2**: an open PR whose body contains `#N`, which is not E1, and which was created no earlier than the issue.
- **E3**: a merged PR that satisfies E1 for an issue that is still OPEN.
- **E4**: a remote branch named `idd/N` or `idd/N-*` that is not a stale merged leftover; or a branch of that name that exists only in the clone, is no stale merged leftover and has a commit that is not on the default branch. The second form carries `"local": true` and is what a run leaves that stopped before its push.
- **E6**: a commit that is not on the default branch and whose message contains `Refs #N`, on a branch that is not a stale merged leftover.
- **E7**: an open PR of the issue's repository that is not E1 and that the issue's own body names on a line `**PR**:` (a list marker before it and a full-width colon are allowed) below the heading `## Current Status`, outside a fenced code block and before the next `#` or `##` heading. The PR is named by `#P`, by `OWNER/REPO#P` of that repository or by its address there, also as a link to that address or in bold, and in no other form. Only the references the line's value starts with SHALL count, with `,` (or `，`) or `、` between them: reading stops at the first other word, and text that is struck out or in an HTML comment SHALL be read as absent. Before a reference only these MAY stand (closed list): the words `PR`, `draft` and `open` in any letter case, each with or without a colon after it, an opening bracket (`(`, `（`, `[`, `<`), backticks, and the marks of bold and italic text. An open PR that the value names further on SHALL NOT be reported as E7. It is reported whenever it was created, also before the issue. The entry carries `trusted`: `true` when the issue's author has the association OWNER, MEMBER or COLLABORATOR, else `false`, because anyone can open an issue and edit its body. The association SHALL be asked for only when such a PR was found; when it cannot be read, `trusted` is `false`, the lookup of that issue counts as failed, and the reason names the PR.

`#N` SHALL match only when the character before `#` is not one of `A-Za-z0-9_/-` and the character after the digits is not a digit, so that `codex-pro#7`, `owner/repo#7` and `#70` do not match `#7`.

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
| `none yet, wait for #327 to merge`, `#330 (stacked on #327)` or `#330, then #327` after `**PR**:` | OWNER | `clear`, none; the reason names PR 327 as not counted |
| `(none) <!-- not #327 -->` or `~~#327~~ (superseded)` after `**PR**:` | OWNER | `clear`, none, and no reason |
| `**PR**: #330, #327`; `**PR**: ~~#330~~ #327` | OWNER | `blocked`, E7 |
| `PR #327`, `draft #327`, `open #327`, `` `#327` ``, `(#327)`, `（#327）` or `__#327__` after `**PR**:` | OWNER | `blocked`, E7 |
| `**PR**: #328 (stacked on #327)` | OWNER | `resume`, E7 of 328 alone; the reason names PR 327 as not counted |
| `**PR**: #327`, also with text after it, as a list item, with `：`, as `test/repo#327` or as the PR's address in `test/repo` | OWNER, MEMBER, COLLABORATOR | `blocked`, E7 |
| `**PR**: #327` | NONE, CONTRIBUTOR | `clear`, E7 with `trusted` `false`; the reason names PR 327 |
| `**PR**: #327` | cannot be read | `unknown`, E7 with `trusted` `false` |
| `**PR**: #328` | OWNER | `resume`, E7 |
| `**PR**: #329` | OWNER | `blocked`, E1 alone |
| `**PR**: #330`; `**PR**: other/repo#327`; `**PRs**: #327`; `the PR is #327` | OWNER | `clear`, none |
| no such line there; `**PR**: #327` above it, below a later `##` heading, below a quoted heading or in a fence | OWNER | `clear`, none |

### Requirement: An issue SHALL get exactly one verdict

The helper SHALL assign each issue one of `blocked`, `resume`, `unknown` or `clear`, and SHALL list all evidence regardless of the verdict. When the verdict is not `blocked`, its reason SHALL also name every E7 whose issue's author cannot write to the repository, and every open PR that is not E1 and stands on such a `**PR**:` line where E7 does not count it, because a caller may print the verdict and the reason alone; a reason with the verdict `clear` SHALL NOT stop a caller.

- `blocked`: at least one E1, or E7 with `trusted` `true`, whose head branch is not `idd/N` or `idd/N-*`, or at least one E3 that is not excused by a reopen.
- `resume`: no blocking evidence, and an E1, or E7 with `trusted` `true`, whose head branch is `idd/N` or `idd/N-*`, or an E4.
- `unknown`: no blocking evidence, and a lookup failed or a list was truncated. A failed lookup of the pull requests of a separate code repository comes before `resume`; any other failed lookup comes after it.
- `clear`: none of the above.

An E3 SHALL NOT be blocking when the issue has a `reopened` event later than that PR's merge time; it SHALL still be listed. When both an own `idd/N-*` PR and another PR that declares the issue exist, the verdict SHALL be `blocked`.

#### Scenario: Merged PR, issue still open

- **GIVEN** a merged PR with the line `Closes #12` and issue 12 is OPEN with no later reopen
- **WHEN** the helper is called for 12
- **THEN** the verdict SHALL be `blocked`
- **AND** the evidence SHALL name the PR as E3

#### Scenario: Merged PR, issue reopened afterwards

- **GIVEN** the same PR and a `reopened` event on issue 12 dated after the PR's merge time
- **WHEN** the helper is called for 12
- **THEN** the verdict SHALL NOT be `blocked` because of that PR
- **AND** the PR SHALL still be listed

#### Scenario: The run's own PR

- **GIVEN** an open PR whose head is `idd/258-isolated-bootstrap-test-timeout` and whose body has `Refs #258`
- **WHEN** the helper is called for 258
- **THEN** the verdict SHALL be `resume`

#### Scenario: Own PR and a foreign declaring PR

- **GIVEN** the own PR of the previous scenario and another open PR from `codex/258-x` that has `Refs #258`
- **WHEN** the helper is called for 258
- **THEN** the verdict SHALL be `blocked`

### Requirement: The helper can take the state and creation time of issues from a listing

`check-existing-work.sh` SHALL accept `--issues-file F` before the repository argument, where F is a JSON array of issue objects a caller has already listed. For an issue number whose entry in F carries both a state (`OPEN` or `CLOSED`, any letter case) and a creation time (`createdAt`), the helper SHALL use those two values and SHALL NOT read the issue again; any other number SHALL be read as without the flag. With the flag the issue numbers MAY be left out: the helper SHALL then answer for every entry of F whose state is `OPEN`, and when F holds none it SHALL print an answer without issues, exit 0 and fetch no PR list. A file that cannot be read, is not JSON, or is not an array of objects SHALL be a usage error (exit 2). The matching, the evidence kinds and the verdicts SHALL be the same with and without the flag, with one exception: E7 is not looked for in an issue whose state and creation time came from F, because a listing does not say whether the issue's author can write.

#### Scenario: A listing of twenty open issues

- **WHEN** a caller that has already fetched twenty open issues with their creation times calls the helper once with `--issues-file` and no issue number
- **THEN** the helper SHALL fetch the open PR list and the merged PR list once each
- **AND** it SHALL NOT read any of the twenty issues again

##### Example: issue metadata from a listing gives the same answer without a read per issue

The file lists #12 and #14 as OPEN with a creation time, #16 as CLOSED, and #17 as OPEN without a creation time. A merged PR has the line `Closes #12`.

| Call | Issues in the answer | Issues read one by one |
| --- | --- | --- |
| `--issues-file F`, no number | 12, 14, 17 | 17 |
| `--issues-file F 12 18` | 12, 18 | 18 |
| no flag, `12 14 17` | 12, 14, 17 | 12, 14, 17 |
| `--issues-file` of a file that only lists a CLOSED issue, no number | none, exit 0, no PR list fetched | none |

- **GIVEN** the file and the PR of the text above
- **WHEN** the helper is called as in the first and as in the third row
- **THEN** both answers hold the same verdict and evidence for 12, 14 and 17, and #12 has the merged PR as E3

## ADDED Requirements

### Requirement: idd-update SHALL keep the lines that name a pull request

When `idd-update` rebuilds `## Current Status`, the new block SHALL hold every `**PR**:` line of the old one that E7 reads, verbatim and above the first `###` section, because the lookup before work starts reads it there and every later skill rebuilds the block. It SHALL NOT change, add or remove such a line by its own judgement.

#### Scenario: Current Status is rebuilt after a PR was named in it

- **GIVEN** an issue whose `## Current Status` has the line `**PR**: #327`
- **WHEN** `/idd-diagnose` runs and updates the issue's Current Status
- **THEN** the new block SHALL have the same line, and the next lookup SHALL still report PR 327 as E7

##### Example: what an update does with the **PR** lines

| old Current Status | new Current Status |
| --- | --- |
| `**PR**: #328 (stacked on #327) <!-- ours -->` | the same line, with the text and the comment after it |
| two `**PR**:` lines | both, unchanged |
| no such line | none |
