# idd-verify-routing-record Specification

## Purpose

Where each value of the record `idd-verify` Step 5d hands to `idd-route record` comes from, and what happens when one cannot be read.

## Requirements

### Requirement: Each value of a verify round's routing record has one source

When `idd-route` is installed and the run is not in a standalone clone, `idd-verify` Step 5d SHALL hand one record of the round to `idd-route record` with the outcome `in_review`, through `scripts/routing-record.py`. The values and their sources are the rows below, and the list is closed: no value SHALL be taken from another source by similarity.

| value | source |
| --- | --- |
| agent | an argument given by the session that runs the round: who implemented the change the round reviewed |
| signals | an argument given by that session: words of the controlled vocabulary, comma separated; may be empty |
| complexity | the `### Complexity` of the latest trusted Diagnosis comment of the issue, read by `idd_parse_complexity` |
| scope files, scope lines | the round's `diff.patch`: its `diff --git` lines, and the added and removed lines inside its hunks |
| round trips | the comments on the issue whose opening line is a verify report heading that names the issue (`## Verify: … #N`) or a pointer heading (`## Verify (…`, for example `## Verify (via PR #50)`) |
| blocking, medium, low, followups | the findings tables of the round's report as GitHub renders it |
| recorded-by | `idd-verify-` followed by the version in the plugin's `plugin.json` |

The agent SHALL be put in lower case, and a version written as two single digits joined by a hyphen SHALL be written with a dot (`claude-opus-5-5` becomes `claude-opus-5.5`); no other change is made to it. An agent that is empty, or that holds a character other than a letter, a digit, `.` or `-`, or that does not start with a letter or a digit, is not a name. Each signal SHALL be lower-case letters, digits and `_`, starting with a letter; with no signals the `--signals` flag is left out.

The complexity recorded SHALL be `Simple`, `Plan` or `Spectra`. A comment is counted only when its author can write to the repository (association `OWNER`, `MEMBER` or `COLLABORATOR`) or is the account running the pipeline, the rule that decides which Diagnosis is trusted; that account's login SHALL be looked up at most once. Round trips are counted on the issue in every mode: a PR-mode or cluster round leaves a pointer on the issue, and the report of the current round is posted before this step.

A findings table is a table whose last header cell is `Action`. The counts SHALL be:

- blocking: the rows whose Action is `Blocking`, whatever their Severity;
- followups: the rows whose Action is `Follow-up`;
- low: the rows whose Action is `In-scope fix`, `Follow-up` or `Needs decision` and whose Severity is `LOW`, `P3` or `INFO`;
- medium: the other rows of those three Actions (`MEDIUM`, `P2`, and `CRITICAL`, `HIGH`, `P0`, `P1`, for which `idd-route` has no field of their own);
- a `Rejected` row is in no count.

A Severity cell with several levels takes the most severe. Text of the report outside the findings tables SHALL NOT change a count.

The bash block of the step SHALL be marked in the skill and executed as written by a suite, under bash and zsh.

#### Scenario: a round with findings

- **WHEN** the report's findings table has a `Blocking` row, two `Follow-up` rows at `P2` and `HIGH`, an `In-scope fix` row at `LOW` and a `Rejected` row, and a paragraph of the report also says Blocking
- **THEN** the record has 1 blocking, 2 medium, 1 low and 2 followups

##### Example: what one round records

| given | recorded |
| --- | --- |
| agent `Claude-Opus-5-5` | `claude-opus-5.5` |
| agent `claude-opus-4-5-20251101` | `claude-opus-4.5-20251101` |
| agent `CODEX-xhigh` | `codex-xhigh` |
| signals `single_handler,multi_file` | `single_handler,multi_file` |
| no signals | the record is written without `--signals` |
| a Diagnosis by the owner with Complexity `Plan — two files and a decision` | complexity `Plan` |
| on the issue: a report `## Verify: #42`, a pointer `## Verify (via PR #50)`, a third report; also a report for `#420`, a comment that only quotes the heading, and a `## Verify: #42` comment by an author who cannot write | round trips 3 |
| a diff of two files with six changed lines, one of them a removed line that reads `-- old` | 2 files, 6 lines |
| rows: `P1` Blocking; `P2` Follow-up; `LOW (one reviewer says MEDIUM)` In-scope fix; `HIGH` Follow-up; `HIGH` Rejected; `INFO` Needs decision | 1 blocking, 3 medium, 1 low, 2 followups |
| plugin version `X.Y.Z` | recorded-by `idd-verify-X.Y.Z` |


<!-- @trace
source: idd-434-verify-routing-record
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/routing-record.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/agent-routing.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/verify-routing-record/test.sh
-->

---
### Requirement: A value that cannot be read writes no record

When any value of the record cannot be read, the step SHALL NOT call `idd-route record`. It SHALL print one line that begins `routing outcome not recorded:` and gives the reason, and the verify round SHALL go on. A count that cannot be read SHALL NOT be recorded as 0. The output of `idd-route record` SHALL NOT be hidden, and when it exits with a code other than 0 the same line SHALL say so.

This holds for every value; the Example below lists the cases the suite checks.

#### Scenario: the session does not name the agent

- **WHEN** the step runs and no agent was given
- **THEN** `idd-route` is not called, one line beginning `routing outcome not recorded:` is printed, and the step ends without an error

##### Example: a value that cannot be read

| what is wrong | result |
| --- | --- |
| no agent, or an agent that is not a name (`<agent>`, `claude opus`) | no record; one line |
| signals that are not words (`single handler`, `a,,b`, `Single_Handler`) | no record; one line |
| the issue is not a number, or the round's directory is not there | no record; one line |
| the round has no `diff.patch`, or it names no file; the round has no report | no record; one line |
| the comments of the issue cannot be read | no record; one line |
| no trusted Diagnosis; no `### Complexity`; a value that is not a tier, is parked, or is a tier other than the three | no record; one line |
| no verify report or pointer on the issue, or only ones by authors who cannot write | no record; one line |
| GitHub does not render the report | no record; one line |
| a findings row with an Action outside the five, with a Severity that does not read (other than on a Blocking or Rejected row), or with missing cells; a findings table without a Severity column | no record; one line |
| `idd-route record` exits 1 | its message is shown; one line says the record was not written |
| a report without a findings table | a record with four zeros |

<!-- @trace
source: idd-434-verify-routing-record
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/routing-record.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/agent-routing.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/verify-routing-record/test.sh
-->