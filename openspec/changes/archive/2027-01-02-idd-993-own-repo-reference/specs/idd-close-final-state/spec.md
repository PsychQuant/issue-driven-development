## MODIFIED Requirements

### Requirement: idd-close points out a checklist that was written before a later fix round

After Step 0 has passed, `idd-close` SHALL run `scripts/ic-stale.py --repo <issue repository> --issue <N> --cwd <clone>` and show the lines it prints. The step does not apply to a `type=meeting` issue or to `--retroactive`. The helper SHALL take as the issue's checklist the comment that `spec-change.py ic` names (the newest `## Implementation Complete` posted by an OWNER, MEMBER or COLLABORATOR) and SHALL list what came after it. Only these three count, and nothing else is counted by its likeness to one of them:

1. A verify report posted after it, on the issue or on a pull request that a `## Verify (via PR #P)` comment of the issue points at, by an OWNER, MEMBER or COLLABORATOR, that `scripts/verify-gate.py` does not read as clean: its verdict is FAIL, or it is PASS with findings left to fix, or no verdict can be read. A report that the gate reads as PASS is not listed.
2. A commit of a merged pull request that declares the issue, authored after it. A merge commit on the branch is not one. In the issue's own repository a pull request names the issue by `#N` or by that repository's `OWNER/REPO#N`, in another repository only by the full form.
3. A commit of the local history that cites the issue (the bounded pattern of `scripts/lib/issuerefs.py`, the one of the commit lookup of Step 1.6, #348: `#N`, or the `OWNER/REPO#N` of the issue's own repository; any other repository in front is another reference), is not a merge commit, and was authored after it, unless it is the commit a pull request that cites the issue was merged as.

Times SHALL be compared as instants: a comment's `created_at` and a commit's author date. The commit a pull request was merged as SHALL NOT count, because a squash merge is made after the Implementation Complete and cites the issue.

The first line the helper prints SHALL be one of these four, and it SHALL exit with status 0 for each:

| first line | when |
| --- | --- |
| `checklist staleness: #N has no Implementation Complete — not checked` | no such comment |
| `checklist staleness: nothing after the newest Implementation Complete of #N (<time>): no verify report that did not pass, no commit` | nothing of the three |
| `note: the checklist of #N may be out of date — after its newest Implementation Complete (<time>) there are:` | at least one; each report and commit follows on its own line, reports first, commits oldest first |
| `note: checklist staleness of #N could not be checked (<reason>)` | the comments or the Implementation Complete could not be read |

What could not be read (the issue's pull requests, the comments of a pull request, the local history) SHALL be said on a line of its own, and a local commit that may be a merge commit because the pull requests could not be read SHALL be listed with that said. The helper reads the verify reports of the first five pull requests the issue points at; the others SHALL be named on such a line as not read, never taken as having no report. Every report and every commit SHALL get a line of its own, however many there are.

The lines are a hint. `idd-close` SHALL NOT ask a question because of them, SHALL NOT refuse to close, and SHALL NOT count them among the warnings of Step 1.6. Under an orchestrated close (`ORCHESTRATED BY /idd-all`) the close SHALL NOT stop because of them; the lines go into the output. When the helper does not run, `idd-close` SHALL print one line that says the check was not made and go on.

No step posts the checklist again after a fix round: the writing end is not part of this requirement.

#### Scenario: a fix round after the checklist was posted

- **WHEN** a verify report with the verdict FAIL and a commit on the issue's pull request both come after the newest Implementation Complete
- **THEN** `idd-close` prints the hint with the report and the commit, and the close goes on without a question

#### Scenario: an orchestrated close of an issue that had a fix round

- **WHEN** `/idd-all` calls `idd-close` for such an issue
- **THEN** the hint is in the output and the close does not stop because of it

##### Example: a squash merge after the Implementation Complete is not a fix round

- **GIVEN** an Implementation Complete at 2026-03-02T10:00:00Z, a verify report after it that the gate reads as clean, and a local commit `feat: the change (#5) (#12)` authored at 2026-03-03T18:00:00+08:00 that is the `merge_commit_sha` of merged PR #12, which declares `#5` and whose own commits were authored before the Implementation Complete
- **WHEN** the helper runs
- **THEN** it prints `checklist staleness: nothing after the newest Implementation Complete of #5 (2026-03-02T10:00:00Z): no verify report that did not pass, no commit`
- **AND** when the list of pull requests cannot be read, the hint is raised, the commit is listed with `(may be the commit a pull request was merged as: the pull requests could not be read)`, and a line says `(the issue's pull requests could not be read)`

##### Example: a squash merge that names the issue with its repository in front

- **GIVEN** the issue #5 of `o/r`, whose clone has `o/r` as `origin`, and the same squash merge, where the commit is `feat: the change (o/r#5) (#12)` and the text of pull request #12 says only `Refs o/r#5`
- **WHEN** the helper runs
- **THEN** it prints the same line `checklist staleness: nothing after …`: the commit is the one pull request #12 was merged as
- **AND** a commit of pull request #12 that was authored after the Implementation Complete is listed

##### Example: a fix round after the Implementation Complete

- **GIVEN** the same issue, a report with a Blocking finding posted at 12:00, a commit `fix: what the verify found (#5)` of PR #12 authored at 15:00, and a clean report at 16:00
- **WHEN** the helper runs
- **THEN** it prints the `note:` line, then the report of 12:00 as `verify report that did not pass (FAIL)` with its URL, then `commit 2222222 of PR #12 (2026-03-02T15:00:00Z): fix: what the verify found (#5)`, then the closing line, and nothing about the clean report, the commit the pull request was merged as, or a merge commit `Merge branch main into idd/5-x` on the branch
- **AND** a newer Implementation Complete posted at 17:00 by a MEMBER makes the answer `nothing after`, and one posted by an account that is none of the three associations does not
- **AND** a report posted before the Implementation Complete, a report by an account that is none of the three associations and a report that passed are not listed, and a report without a verdict line is listed as `whose verdict could not be read`
- **AND** a report on pull request #12 is read when the issue holds `## Verify (via PR #12)`, and `(the verify reports on pull request #12 could not be read)` is printed when its comments cannot be read
- **AND** without a pull request, a local commit authored at 15:00+08:00 after an Implementation Complete at 06:00Z is listed, so is one that cites `o/r#5`, and commits that cite `#50` or `x/y#5` are not
