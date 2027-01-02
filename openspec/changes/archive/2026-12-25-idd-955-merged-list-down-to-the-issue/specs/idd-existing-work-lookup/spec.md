## MODIFIED Requirements

### Requirement: A failed lookup or a truncated list SHALL be reported as unknown, never as clear

When `gh` or `git ls-remote` fails, or when a PR list reaches its limit, the helper SHALL say so and SHALL NOT return `clear` for an issue it could not check completely. Calling skills SHALL print the `unknown` verdict and continue; they SHALL NOT stop on it. A calling skill that gets no output from the helper (the helper crashed or could not start) SHALL treat every issue it asked about as `unknown`; it SHALL NOT print or act on an empty verdict.

The merged PR list is read newest-created first, page by page; GitHub lists the PRs that were closed without a merge among the merged ones. The helper SHALL read it on until a page ends with a PR created strictly before the oldest issue of the call, and at least until it has seen 100 merged PRs, whose head commits tell a leftover branch. It SHALL stop earlier only in two cases: the list ends, or it reaches its limit. A PR that two pages hold SHALL count once.

A list that was not read to its end has one exception, and only this one; it SHALL NOT be extended to the open list or to any other lookup. A PR created before the issue is never reported. So when the merged list was not read to its end and the PR created earliest among those read was created strictly before the issue, what was not read SHALL NOT count as a truncated list for that issue: its verdict SHALL be decided on the evidence, and `notes` SHALL carry one line that says so. The bound is the PR's creation time, not its merge time. The exception is decided for each issue of the call separately. It SHALL NOT apply when the list read is not ordered newest-created first or a PR in it has no creation time; `errors` SHALL then say that the order was not the expected one. `truncated` SHALL be `true` whenever a list was not read to its end, and `errors` SHALL carry the line about the merged list's limit only when at least one issue of the call is not covered by the exception. That line SHALL say which limit it was and down to which day the list was read. The answer for an issue the merged list was not read whole for SHALL carry `merged_unread` with the reason, whatever its verdict is, and no other answer SHALL carry it. When a later page of the merged list cannot be read, the helper SHALL keep what it read before: the exception applies to it in the same way, and `errors` SHALL name the failed read and the day.

The open list SHALL be read page by page too, to its end or its limit. The limit is 1000 open PRs and 1000 merged ones; a caller MAY give another one from 100 to 10000 for both (`--pr-limit L`). A PR that was closed without a merge SHALL NOT count toward the limit of the merged list. That list has a second limit, which counts pages whatever is on them: 30, or three times as many as the merged PRs of the first limit fill when that is more. `limits` SHALL hold those entries of `errors` that are a limit of the helper: a list that is longer than what was read, or that is not in the order its limit relies on. Every other entry of `errors` is a read that failed, and a failed read about a single issue SHALL be there too when other evidence decides the verdict of that issue, such as who wrote an issue that names a pull request (E7). It SHALL NOT change the verdict of another issue of the same call. A caller that must not take a failed read for an answer (rest mode, capability `idd-all-rest`) tells the two apart by it.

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

#### Scenario: More open pull requests than one page holds

- **GIVEN** 116 open PRs, none of which names issue 9, which has no other evidence
- **WHEN** the helper is called for issue 9; and again with one more open PR behind them that declares it
- **THEN** the first verdict SHALL be `clear`, with `truncated: false`; the second SHALL be `blocked` (E1)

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
| 1100 created 2026-10-05 | 9 | 11 | `unknown`; the reason names the limit 1000 and the day 2026-10-05 |
| 1100 closed without a merge on top, created 2026-10-05, then 150 merged ones created 2026-09-01 | 9 | 14 | `clear`, no error |
| 3100 closed without a merge, created 2026-10-05 | 9 | 30 | `unknown`; the reason names the limit of 30 pages and the day 2026-10-05 |
| 60 merged and 40 closed without a merge, the last created 2026-09-01, then 200 merged ones | 9 | 2 | `clear` |
| 300 created 2026-09-01, and the second page cannot be read | 9 and 8 | 1 | 9 `clear`, 8 `unknown` with `merged_unread`; `errors` names the failed read, `limits` is empty |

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

#### Scenario: a read about one issue failed

- **WHEN** what decides about one piece of evidence of an issue cannot be read
- **THEN** `errors` names it, whatever the verdict is

##### Example: the author of an issue that has work of its own

- **GIVEN** issue 387, whose Current Status names the open PR 327 of another branch, and whose author cannot be read
- **WHEN** the helper is called for it while it has no branch of its own; while `idd/387-own` is on `origin`; and together with issue 388, which has no evidence
- **THEN** the first verdict is `unknown`; the second is `resume`; in both `errors` names the read that failed, and `limits` does not; and 388 is `clear`

### Requirement: idd-list SHALL show an open issue that a merged PR already declares

`idd-list` SHALL ask the helper, in one call for the whole listing with `--skip-branches` and `--issues-file`, about the open issues it lists, and SHALL NOT match merged PRs with a pattern of its own. `scripts/pr-ref-index.py` SHALL copy the answer into its output: `merged` names, for each open issue, the merged PRs that are E3 evidence not excused by a later reopen, and `merged_lookup` carries a status and the issues the helper could not answer for. The status SHALL be one of `ok`, `not-run` (no answer was handed over), `unreadable` (the answer is missing, empty or not the helper's JSON) and `not-applicable` (a listing of closed issues); an open issue the answer leaves out SHALL count as unknown, never as clear. Whether the merged PRs were read is its own question, and it is answered for each issue: an open issue without a merged declaring PR SHALL count as unknown when the helper says that the merged list was not read whole for it (`merged_unread`), also when an open PR settled its verdict at `blocked`, and SHALL NOT count as unknown because of another issue of the listing. A listing of closed issues SHALL NOT call the helper.

What the listing shows is a closed list of three rows:

- An issue in `merged` whose group is actionable or undiagnosed, whose phase is not `tracking` and which no open PR declares SHALL be listed under the actionable group with the next step `/idd-close #N` and the note `already merged in PR #P`; it SHALL NOT be offered a diagnose or implement command.
- Any other issue in `merged` SHALL keep its row as it is, with the note `already merged in PR #P` added and no further command.
- When the lookup is incomplete (`merged_lookup.unknown` is not empty, or the status is `not-run` or `unreadable`) the suggestions SHALL stay as they are and the footer SHALL print the reason.

#### Scenario: The work of an open issue was merged

- **GIVEN** an open issue 12 without a Diagnosis, and a merged PR 30 with the line `Closes #12`
- **WHEN** `/idd-list` lists issue 12
- **THEN** its next step SHALL be `/idd-close #12` with the note `already merged in PR #30`
- **AND** it SHALL NOT be `/idd-diagnose #12`

#### Scenario: The merged PR list failed and an open PR declares the issue

- **GIVEN** an open PR declares issue 15, so the helper answers `blocked` for it, and the merged PR list failed
- **WHEN** `/idd-list` lists issue 15
- **THEN** the footer SHALL name issue 15 among the issues whose merged-PR lookup is incomplete

#### Scenario: The merged PR list was read for some of the issues

- **WHEN** the merged list was not read to its end, because a later page failed or a limit was reached
- **THEN** only the issues that what was not read could matter for are named as incomplete

##### Example: a later page that cannot be read

- **GIVEN** 100 merged PRs on the first page, all created 2026-10-03, one of them with the line `Closes #24`; a second page that cannot be read; issue 21 created 2026-10-04; issues 22, 23 and 24 created 2026-10-01; and an open PR that declares issue 23
- **WHEN** the helper is called for the listing and `pr-ref-index.py` gets its answer
- **THEN** `merged` names issue 24, `merged_lookup.unknown` names 22 and 23 with a reason that ends in `(read down to 2026-10-03)`, and 21 is not named

#### Scenario: The merged PR list could not be read

- **GIVEN** the helper answers `unknown` for issue 12 because the merged PR list failed
- **WHEN** `/idd-list` lists issue 12
- **THEN** the suggestion for 12 SHALL be the one it gets without the lookup
- **AND** the footer SHALL name issue 12 and the reason

##### Example: the listing names the merged PR the helper names

Issues 12 to 15 are OPEN. Merged PRs: 30 `Closes #12`; 31 `Refs #13`, and #13 was reopened after it merged; 33 `Fixes #15`; 34 mentions #14 in a sentence. Open PR 32 has `Refs #15`.

| Issue | `merged` | The helper asked directly (`/idd-all`) |
| --- | --- | --- |
| 12 | PR 30 | E3 PR 30, verdict `blocked` |
| 13 | none | E3 PR 31, excused |
| 14 | none | no E3 |
| 15 | PR 33 (and its row keeps open PR 32) | E3 PR 33 |

- **GIVEN** the issues and PRs of the text above
- **WHEN** the Step 3.5 block of the skill runs, and the helper is called with the four numbers as arguments
- **THEN** for every issue the PRs in `merged` equal the helper's E3 evidence that is not excused

## ADDED Requirements

### Requirement: No pull request is missed when one leaves a list while it is read

A pull request that leaves a list between the reads of two pages (a closed one is reopened, an open one is closed) moves those behind it up. The helper SHALL read the open and the merged list of the issue's repository, and those of a separate code repository, so that every page begins at or before the last pull request that was read. When a page holds none that was read before, the helper SHALL NOT use it; it SHALL go back and read again from further up. When that did not help three times, the list SHALL count as one whose next page could not be read: `errors` SHALL say that the list changed while it was read, `limits` SHALL NOT, and what was read before stays.

#### Scenario: a row leaves a list between two pages

- **WHEN** pull requests leave a list after its first page was read
- **THEN** the helper reads those that moved up, or says that it could not read the list

##### Example: what is read when rows leave the list

Issue 9 was created at 2026-10-01T00:00:00Z. PR 77 has the line `Refs #9` and is the 101st of its list.

| the list | what leaves it after the first page was read | the answer for issue 9 |
| --- | --- | --- |
| merged | 1, 2 or 40 of the first page, once | `blocked` (E3, PR 77), no error |
| open, with `--pr-limit 1000` | 2 of the first page, once | `blocked` (E1, PR 77), no error |
| open, of the separate code repository | 2 of the first page, once | `blocked` (E1, PR 77, one entry), no error |
| merged, 1000 PRs without PR 77 | 90 more before every read | `unknown`; `errors` says that the list changed while it was read, `limits` is empty; an issue created 2026-11-01 is `clear` |

- **GIVEN** the list of the row, and no other evidence
- **WHEN** the helper is called for issue 9
- **THEN** it answers as the row says
