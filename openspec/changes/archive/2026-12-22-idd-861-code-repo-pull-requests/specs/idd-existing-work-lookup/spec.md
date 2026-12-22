## MODIFIED Requirements

### Requirement: One helper SHALL answer whether work already exists for an issue

A script `scripts/check-existing-work.sh <owner/repo> <issue-number>...` SHALL return, for every issue number given, a verdict and the list of evidence it found, as JSON on stdout. It SHALL fetch the open PRs, the merged PRs and the remote branches once for the whole call and match every issue on the client side. It SHALL be the only implementation of the question "does work already exist for issue N" (the evidence kinds and the verdict): no calling skill SHALL carry its own matcher for "which PR addresses issue N". The exit status SHALL be 0 whenever a result was produced, including a result whose verdict is `unknown`, 1 when no result could be produced at all, and 2 for a usage error.

The rule for whether a text references `#N` has two layers, mentioned and declared, and SHALL have one definition: the module `scripts/lib/issuerefs.py`. The helper SHALL import it and SHALL NOT define the pattern itself. Besides the helper, exactly these programs and modules import the module directly, and this list SHALL NOT be extended by analogy: `scripts/lib/issueprs.py`, which looks up the pull requests of an issue where the code is; `scripts/ic-stale.py` and `scripts/no-repo-change.py`, which look for commits that cite an issue; `scripts/rest-queue.py`, which reads which issues the commits of local `idd/` branches name; `scripts/pr-ref-index.py`, which sorts the open PRs of a whole `idd-list` listing into declared and mentioned (requirement "The idd-list index SHALL use the same matching rule"); `scripts/issue-ref.py`, which prints the same rule as a pattern for `git log -E --grep`; and `scripts/marketplace-members.py`, which looks up the commits of an issue to narrow the plugins to sync (both: requirement "A commit lookup for an issue SHALL use the bounded pattern"). None of them asks a question about existing work; for that, `idd-list` calls the helper like every other skill. When the module cannot be loaded the helper SHALL exit 1 with nothing on stdout and name the module on stderr, so that its callers read the result as `unknown`.

#### Scenario: Several issues in one call

- **WHEN** the helper is called with three issue numbers
- **THEN** the PR lists and the branch list SHALL be fetched once, not once per issue
- **AND** the JSON SHALL contain one entry per issue number

#### Scenario: A caller needs the matching rule

- **WHEN** a skill other than the helper needs to know whether work already exists for an issue
- **THEN** it SHALL call the helper and SHALL NOT embed its own pattern

#### Scenario: The idd-list index sorts the PRs of a listing

- **WHEN** `scripts/pr-ref-index.py` decides which open PR declares which listed issue
- **THEN** it SHALL import `scripts/lib/issuerefs.py` and SHALL NOT embed its own pattern

#### Scenario: The module is missing

- **WHEN** the helper runs and `scripts/lib/issuerefs.py` cannot be loaded
- **THEN** it SHALL exit 1, print nothing on stdout and name `issuerefs.py` on stderr

### Requirement: An issue SHALL get exactly one verdict

The helper SHALL assign each issue one of `blocked`, `resume`, `unknown` or `clear`, and SHALL list all evidence regardless of the verdict.

- `blocked`: at least one E1 whose head branch is not `idd/N` or `idd/N-*`, or at least one E3 that is not excused by a reopen.
- `resume`: no blocking evidence, and an E1 whose head branch is `idd/N` or `idd/N-*`, or an E4.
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

### Requirement: idd-close SHALL use the same evidence for its open-PR gate

`idd-close` Step 1.5 SHALL obtain the open PRs that reference the issue from the helper and not from a pattern of its own. The gate SHALL stay as it is: it SHALL refuse to close while any open PR references the issue, whether the evidence is E1 or E2 and whether the PR is the run's own or another's. It SHALL refuse to close, and say why, when the open PR list could not be fetched or reached its limit, or when the helper could not read the issue itself (PRs are matched against the issue's creation time, so an unread issue has no evidence at all), because a closing summary, once posted, notifies everyone watching the issue and cannot be withdrawn (the close itself can be reopened) and an unknown SHALL NOT be read as none. Evidence of a separate code repository (an entry with `repo`) SHALL be left out here and in Step 4.5: `scripts/issue-prs.py` answers for that repository. Step 1.55 SHALL keep its own matching.

#### Scenario: Close with an open PR that only mentions the issue

- **GIVEN** an open PR that mentions `#N` without declaring it
- **WHEN** `/idd-close #N` runs
- **THEN** it SHALL refuse to close, as it does today

#### Scenario: Close with the run's own unmerged PR

- **GIVEN** an open PR from `idd/N-x` that declares `#N`
- **WHEN** `/idd-close #N` runs
- **THEN** it SHALL refuse to close

#### Scenario: The open PR list cannot be fetched

- **GIVEN** the helper reports that `gh pr list --state open` failed
- **WHEN** `/idd-close #N` runs
- **THEN** it SHALL refuse to close and print the reason

#### Scenario: The issue itself cannot be read

- **GIVEN** the helper reports that `gh issue view N` failed
- **AND** an open PR declares `#N`
- **WHEN** `/idd-close #N` runs
- **THEN** it SHALL refuse to close and print the reason

## ADDED Requirements

### Requirement: The lookup reads the pull requests of a separate code repository

When `origin` of `--cwd` is another repository on github.com than the one the issue lives in (`place` of `scripts/lib/issueprs.py`), the helper SHALL also read that repository's open and merged pull requests through that module, once per call and not once per issue. Only the full form `OWNER/REPO#N` of the issue's repository counts there; a bare `#N` is that repository's own number. A pull request that declares the issue is E1 or, merged with the issue still open, E3 (excused by a later reopen as before); one that only mentions it is E2. Such an entry SHALL carry `repo`, and its `ref` SHALL be `PR <that repository>#<number>`.

The branches are read from `origin`, so in this case the default branch they are compared with, and the merged pull requests whose head commit makes a branch a leftover, SHALL be that repository's (the issue repository's merged heads count as well).

When those pull requests could not be read, or not whole, an issue without blocking evidence SHALL get `unknown`, also when a branch would give `resume`: a pull request that blocks may be among those not read. The evidence SHALL still be listed, and evidence that blocks SHALL still give `blocked`. When `origin` is on another host its pull requests SHALL NOT be read, and `notes` SHALL say so. With `--skip-branches`, `origin` SHALL NOT be looked at.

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
| the same, and an open pull request in the issue's repository declares it | `blocked` | E1, E4 |
| the branch was squash-merged there and the issue reopened | `clear` | E3, excused |
