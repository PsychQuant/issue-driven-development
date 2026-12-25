## MODIFIED Requirements

### Requirement: A failed lookup or a truncated list SHALL be reported as unknown, never as clear

When `gh` or `git ls-remote` fails, or when a PR list reaches its limit, the helper SHALL say so and SHALL NOT return `clear` for an issue it could not check completely. Calling skills SHALL print the `unknown` verdict and continue; they SHALL NOT stop on it. A calling skill that gets no output from the helper (the helper crashed or could not start) SHALL treat every issue it asked about as `unknown`; it SHALL NOT print or act on an empty verdict.

The merged PR list is read newest-created first, in pages of 100 closed PRs, merged or not. The helper SHALL read it on until a page ends with a PR created strictly before the oldest issue of the call, and at least until it has seen 100 merged PRs, whose head commits tell a leftover branch. It SHALL stop earlier only in two cases: the list ends, or it reaches its limit. A PR that two pages hold, because another was closed between the two reads, SHALL count once.

A list that was not read to its end has one exception, and only this one; it SHALL NOT be extended to the open list or to any other lookup. A PR created before the issue is never reported. So when the merged list was not read to its end and the PR created earliest among those read was created strictly before the issue, what was not read SHALL NOT count as a truncated list for that issue: its verdict SHALL be decided on the evidence, and `notes` SHALL carry one line that says so. The bound is the PR's creation time, not its merge time. The exception is decided for each issue of the call separately. It SHALL NOT apply when the list read is not ordered newest-created first or a PR in it has no creation time; `errors` SHALL then say that the order was not the expected one. `truncated` SHALL be `true` whenever a list was not read to its end, and `errors` SHALL carry the line about the merged list's limit only when at least one issue of the call is not covered by the exception. That line SHALL say down to which day the list was read. When a later page of the merged list cannot be read, the helper SHALL keep what it read before: the exception applies to it in the same way, and `errors` SHALL name the failed read and the day.

The limit is 100 for the open list and 1000 for the merged one; a caller MAY give another one from 100 to 10000 for both (`--pr-limit L`). `limits` SHALL hold those entries of `errors` that are a limit of the helper: a list that is longer than what was read, or that is not in the order its limit relies on. Every other entry of `errors` is a read that failed. A caller that must not take a failed read for an answer (rest mode, capability `idd-all-rest`) tells the two apart by it.

#### Scenario: gh fails

- **GIVEN** the PR listing command exits non-zero
- **WHEN** the helper is called for issue 9
- **THEN** the verdict for 9 SHALL be `unknown`
- **AND** the JSON SHALL carry the reason

#### Scenario: The open PR list reaches its limit

- **GIVEN** the open PR listing returns exactly its limit
- **WHEN** the helper is called
- **THEN** the result SHALL carry `truncated: true`
- **AND** an issue with no evidence SHALL get `unknown`, not `clear`

#### Scenario: The merged PR list reaches its limit and the issue is newer than the oldest PR read

- **GIVEN** the merged PR list is not read to its end, newest-created first, and the last PR read was created before issue 9
- **WHEN** the helper is called for issue 9, which has no evidence
- **THEN** the verdict for 9 SHALL be `clear`
- **AND** the result SHALL carry `truncated: true`, no error about the limit, and a note that names the issue

#### Scenario: The merged PR list reaches its limit and every PR read is newer than the issue

- **GIVEN** the merged PR list has more PRs than its limit, and every PR read was created after issue 9, the last one on 2026-10-05
- **WHEN** the helper is called for issue 9, which has no evidence
- **THEN** the verdict for 9 SHALL be `unknown`, with the reason `merged PR list reached its limit (1000); read down to 2026-10-05, older merged PRs were not checked`

#### Scenario: An issue older than the first hundred merged pull requests

- **WHEN** the helper is called for an issue that is older than every PR of the first page of the merged list
- **THEN** it SHALL read on until it has the PRs created since that issue, or until the limit

##### Example: the merged list is read down to the issue

Issue 9 was created at 2026-10-01T00:00:00Z, issue 8 at 2026-08-01T00:00:00Z.

| the merged list, newest-created first | asked about | pages read | the answer |
| --- | --- | --- | --- |
| 250 created after issue 9, then 100 created 2026-09-01 | 9 | 3 | `clear`, no error |
| 200 created after issue 9, the next one with the line `Refs #9`, then 100 created 2026-09-01 | 9 | 3 | `blocked` (E3) |
| 1100 created 2026-10-05 | 9 | 10 | `unknown`; the reason names the limit 1000 and the day 2026-10-05 |
| 60 merged and 40 closed without a merge, the last created 2026-09-01, then 200 merged ones | 9 | 2 | `clear` |
| 300 created 2026-09-01, and the second page cannot be read | 9 and 8 | 1 | 9 `clear`, 8 `unknown`; `errors` names the failed read, `limits` is empty |

- **GIVEN** the merged list of the row, and no other evidence
- **WHEN** the helper is called for the issues of the row
- **THEN** it reads that many pages and answers as the row says

#### Scenario: The helper produces no output

- **GIVEN** the helper exits non-zero without printing anything
- **WHEN** `idd-all`, `idd-all-chain`, `idd-implement` or `idd-diagnose` runs its existing-work step for issue 5
- **THEN** it SHALL print `verdict=unknown` for 5

##### Example: the merged list at its limit is bounded by the issue's creation time

Issue 9 was created at 2026-10-01T00:00:00Z and has no evidence unless the row says so. The limit is 1000.

| the merged PRs, in the order returned | verdict for 9 | errors |
| --- | --- | --- |
| 150 created 2026-09-01, merged 2026-10-05 | `clear` | none about the limit |
| three created after the issue, the first of them with the line `Refs #9`, then 97 created 2026-09-01 | `blocked` (E3) | none about the limit |
| 1100 created 2026-10-05 | `unknown` | the merged list reached its limit |
| 999 created 2026-10-05, then two created 2026-10-01T00:00:00Z | `unknown` | the merged list reached its limit |
| one created 2026-09-01 first, then 1099 created 2026-10-05 | `unknown` | the list was not ordered newest-created first |
| 1100 created 2026-09-01, called for issue 8 (created 2026-08-01) and issue 9 together | 8 `unknown`, 9 `clear` | the merged list reached its limit |

#### Scenario: a caller tells a limit from a failed read

- **WHEN** a caller needs to know whether reading again could change the answer
- **THEN** `limits` names the errors for which it could not

##### Example: a list that was cut and one that could not be read

- **GIVEN** 150 merged pull requests that were all created after issue 9, and no evidence for it
- **WHEN** the helper is called for issue 9 with `--pr-limit 100`, with `--pr-limit 1000` and without the option, and with an open list that cannot be read; and with `--pr-limit` as `99`, `10001` or `x`
- **THEN** the first answer is `unknown` with the limit in `errors` and in `limits`; the second and the third are `clear` with both empty; in the fourth `errors` names the failed read and `limits` does not; and the last three are usage errors (exit 2)
