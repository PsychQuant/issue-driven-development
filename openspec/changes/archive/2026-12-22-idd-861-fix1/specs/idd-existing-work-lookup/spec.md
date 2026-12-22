## MODIFIED Requirements

### Requirement: The lookup reads the pull requests of a separate code repository

When `origin` of `--cwd` is another repository on github.com than the one the issue lives in (`place` of `scripts/lib/issueprs.py`), the helper SHALL also read that repository's open and merged pull requests through that module, once per call and not once per issue. Only the full form `OWNER/REPO#N` of the issue's repository counts there; a bare `#N` is that repository's own number. A pull request that declares the issue is E1 or, merged with the issue still open, E3 (excused by a later reopen as before); one that only mentions it is E2. Such an entry SHALL carry `repo`, and its `ref` SHALL be `PR <that repository>#<number>`.

The branches are read from `origin`, so in this case the default branch they are compared with, and the merged pull requests whose head commit makes a branch a leftover, SHALL be that repository's (the issue repository's merged heads count as well). A merged pull request counts for this whenever it was created, also before the issue: the head commits of every merged one on the pages that were read.

The open and the merged list SHALL be read each by itself: what one holds SHALL count when the other could not be read. When one of them could not be read, or not whole, an issue without blocking evidence SHALL get `unknown`, also when a branch would give `resume`: a pull request that blocks may be among those not read. The evidence SHALL still be listed, and evidence that blocks SHALL still give `blocked`. When `origin` is on another host its pull requests SHALL NOT be read, and `notes` SHALL say so. With `--skip-branches`, `origin` SHALL NOT be looked at.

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
