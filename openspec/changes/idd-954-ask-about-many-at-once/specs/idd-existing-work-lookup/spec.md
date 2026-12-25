## ADDED Requirements

### Requirement: A read about one issue decides about that issue only

When the helper is asked about several issues and a read that is about one of them fails (the issue itself, or the events that say whether it was reopened), it SHALL answer for that issue as if it had been asked about it alone, and SHALL answer for every other issue of the call as if the read had not been made. `errors` SHALL name the failed read. An answer about an issue that gives no creation time, and events that cannot be parsed, SHALL count as a read that failed. The entry of a merged pull request (E3) for whose issue the events could not be read SHALL carry `events_unread` as `true`: it blocks only because nothing says that the issue was reopened. A failure of a read the whole call shares (the first page of a pull request list, the fetch, the default branch) SHALL still leave every issue without blocking evidence at `unknown` or `resume`. The helper MAY read several issues at the same time.

#### Scenario: one issue of a call cannot be read

- **WHEN** a caller asks about several issues and one of them cannot be read
- **THEN** that one is `unknown`, and the others get the answer they get without it

##### Example: one read that fails among several issues

| the call | what fails | the verdicts | `errors` |
| --- | --- | --- | --- |
| 2 1 3 | reading issue 2 | 2 `unknown`, 1 and 3 `clear` | the read of issue 2; `limits` is empty |
| 2 1 | the answer for issue 2 has no creation time | 2 `unknown`, 1 `clear` | the read of issue 2 |
| 3 1 | reading the events of issue 3, which a merged pull request declares | 3 `blocked`, its entry with `events_unread`, 1 `clear` | the read of the events |

- **GIVEN** open issues without other evidence
- **WHEN** the helper is called as in the row
- **THEN** it answers as the row says

## MODIFIED Requirements

### Requirement: The lookup reads the pull requests of a separate code repository

When `origin` of `--cwd` is another repository on github.com than the one the issue lives in (`place` of `scripts/lib/issueprs.py`), the helper SHALL also read that repository's open and merged pull requests through that module, once per call and not once per issue. Only the full form `OWNER/REPO#N` of the issue's repository counts there; a bare `#N` is that repository's own number. A pull request that declares the issue is E1 or, merged with the issue still open, E3 (excused by a later reopen as before); one that only mentions it is E2. Such an entry SHALL carry `repo`, and its `ref` SHALL be `PR <that repository>#<number>`.

The branches are read from `origin`, so in this case the default branch they are compared with, and the merged pull requests whose head commit makes a branch a leftover, SHALL be that repository's (the issue repository's merged heads count as well). A merged pull request counts for this whenever it was created, also before the issue: the head commits of every merged one on the pages that were read.

The open and the merged list SHALL be read each by itself: what one holds SHALL count when the other could not be read. When one of them could not be read, or not whole, an issue without blocking evidence SHALL get `unknown`, also when a branch would give `resume`: a pull request that blocks may be among those not read. The evidence SHALL still be listed, and evidence that blocks SHALL still give `blocked`. Whether a list was read whole is judged for each issue of the call: both lists are read newest-created first down to the oldest issue of the call, so a list that stopped at its limit was read whole for an issue created strictly after the oldest PR it holds, as when that issue is asked about alone; `errors` and `limits` SHALL name such a list only when it was not whole for at least one issue. When `origin` is on another host its pull requests SHALL NOT be read, and `notes` SHALL say so. With `--skip-branches`, `origin` SHALL NOT be looked at.

#### Scenario: a second run on an issue whose pull request is open in the code repository

- **GIVEN** an issue in `o/tracker`, a clone whose `origin` is `o/app`, and an open pull request in `o/app` with the line `Refs o/tracker#11`
- **WHEN** the helper is called for `o/tracker` and 11
- **THEN** the verdict is `blocked` with that pull request as E1

##### Example: the pull requests of a separate code repository

| pull request in the code repository | verdict | evidence |
| --- | --- | --- |
| open, `Refs test/repo#11` | `blocked` | E1, with `repo` |
| open, `Refs #12` | `clear` for 12 | none |
| open, `see test/repo#13` | `clear` | E2 |
| open, declares 14, created before the issue | `clear` | none |
| merged, `Closes Test/Repo#15`, issue open | `blocked` | E3 |

- **AND** one call for these five issues reads the open list and the merged list of that repository once each

##### Example: the branches of a separate code repository are judged by that repository

- **GIVEN** the default branch of the issue's repository is `main` and that of the code repository is `trunk`

| case | verdict | evidence |
| --- | --- | --- |
| a local `idd/11` that `origin/trunk` contains | `clear` | none |
| `origin/idd/11` with a commit of its own | `resume` | E4 |
| the same, and the code repository's open list cannot be read | `unknown`, with that reason | E4 |
| the same, and a merged pull request of the code repository declares it | `blocked` | E3, E4 |
| an open one there declares it, and the merged list cannot be read | `blocked` | E1, E4 |
| the open list cannot be read, and an open pull request in the issue's repository declares it | `blocked` | E1, E4 |
| the branch was squash-merged there and the issue reopened | `clear` | E3, excused |
| the branch was squash-merged there before the issue was created | `clear` | none |

##### Example: a list of the code repository that is cut

- **GIVEN** 1100 open pull requests in the code repository, all created 2026-09-01, issue 8 created 2026-08-01 and issue 9 created 2026-10-01
- **WHEN** the helper is called for 8 and 9, and for 9 alone
- **THEN** 8 is `unknown` with the reason that the list was not read whole; 9 is `clear` in both calls; and `errors` and `limits` name the list once in the first call and are empty in the second
