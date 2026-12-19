## ADDED Requirements

### Requirement: Commits whose changes are already on the default branch do not stop the merge

On the PR path a commit of the reviewed range that does not reference the issue SHALL NOT stop the close stage when one of these holds. The list is closed.

1. It is a merge commit and every parent after its first is already an ancestor of the default branch: the branch was updated from it.
2. None of the paths it changed against its first parent differs between the default branch and the PR head: the commit brings nothing into the squash. This is the work of another issue that was merged by its own pull request.

Any other commit that does not reference the issue SHALL stop the close stage. When its change cannot be told apart from this issue's (both changed the same file), it counts as another's. The stop SHALL name those commits, and SHALL name separately the ones it did not count; a merge SHALL put the latter in its result as `commits_on_default`. The scan for close keywords SHALL read the messages of every commit, these included. The direct-commit path pushes the commits themselves, so there every commit SHALL reference the issue.

#### Scenario: The branch was updated from the default branch

- **GIVEN** a PR branch into which `main` was merged with git's default message
- **WHEN** the close stage runs with every other check passing
- **THEN** it merges the pull request

##### Example: commits that do not name the issue

| Commit without `#7` | Result |
| --- | --- |
| a merge of `main`, no conflict | merged |
| a merge of `main` that settled a conflict | merged |
| two commits of #5, which was squash-merged into `main` before | merged |
| a commit of #8 whose file is not on `main` | stopped, names the commit |
| the same beside a merge of `main` | stopped, names only the commit of #8 |
| a commit of #8 in a file this issue changes too | stopped |
| a merge of a branch that is not on `main` | stopped |
| a merge of `main` whose message has a close keyword | stopped: guardrail 3 |

## MODIFIED Requirements

### Requirement: Merge guardrails gate every automatic merge

Before an automatic merge, `idd-all` SHALL check, in order: the PR's branch is not behind the default branch and does not change `.github/workflows` or `.github/actions`; the newest verify comment this account posted on the issue since the run began is a `## Verify: #<N>` report that was not edited after it was posted and is not hidden, the gate reports `clean` for it with no `Rejected` finding, no Follow-up finding of severity CRITICAL, HIGH, P0 or P1, and no sign of a degraded verify (`process_gaps`), and its reviewed range runs from the merge base of the default branch and the PR head to the PR head; every commit in that range references the issue as `#<N>` or brings nothing of its own into the squash (requirement "Commits whose changes are already on the default branch do not stop the merge"); after the CI wait and right before the merge, the default branch SHALL be fetched again and the branch, publishing, CI-edit, merge-queue and verify-gate checks SHALL run again; the local CI gate (`idd-ci-gate.sh run --commit <verified head>`, capability `local-ci-gate`) exits 0, or it exits 10 (remote mode) and every check reported by `gh pr checks` has succeeded, waiting for pending checks at most as long as `ci.remote_wait_seconds` says (an hour when it is not set; `--ci-timeout` of the call wins) and naming those still pending in the result as `remote_ci_pending`, accepting a result only after the set of checks has stayed unchanged for a 90-second grace period, requiring at least one `pull_request` check when a workflow runs on every pull request, and treating a PR with no checks as passing only when no such workflow exists; any other exit code of the gate (1 fail, 2 timeout, 3 not configured, 4 error, or a code outside the list) SHALL stop the close stage; when the gate exits 0, the close stage SHALL read the PR's remote checks once without waiting, SHALL put the names of failed or cancelled ones in its result as `remote_ci_failed` and of pending ones as `remote_ci_pending` (`remote_ci_failed` reads `not readable` when the checks could not be read), and SHALL NOT stop on any of them; the PR body has no closing reference and no commit subject or body (read from local git over the reviewed range, not from a capped list) carries a `close`, `fix`, or `resolve` keyword before an issue reference (`#<digits>`, `owner/repo#<digits>`, or an issue or pull-request URL, a preceding hyphen or slash included); and the squash subject and body that `idd-all` composes reference the issue only as `Refs #<N>` and pass the same scan. The PR SHALL come from this repository (not a fork) and the default branch SHALL have no merge queue. The merge SHALL be pinned to the verified head commit (`--match-head-commit`), and `idd-all` SHALL confirm that the PR is `MERGED` with a merge commit before invoking `/idd-close`; a PR still open after the merge call SHALL have auto-merge disabled and the run SHALL stop, and a merge it cannot confirm SHALL be reported as possibly merged. If any check fails, `idd-all` SHALL NOT merge, SHALL stop at verified, and SHALL name the failed guardrail in the run report.

#### Scenario: A CI check fails in remote mode

- **GIVEN** the verify gate reports `clean` and the local CI gate exits 10 (`ci.mode` is `remote`)
- **AND** `gh pr checks` reports one failed check named `test`
- **WHEN** the guardrails run
- **THEN** `idd-all` does not merge and the run report contains `Stopped:` naming the CI guardrail and the check `test`

#### Scenario: Local CI decides the CI guardrail

- **GIVEN** the verify gate reports `clean`
- **WHEN** the close stage runs the local CI gate on the verified head
- **THEN** the CI guardrail gives the result in the table below

##### Example: gate exit code, remote checks and the result

| Gate exit | Remote checks on the PR | CI guardrail | `remote_ci_failed` |
| --- | --- | --- | --- |
| 0 (pass) | all passed | passes | empty |
| 0 (pass) | `test` failed | passes | `test` |
| 0 (pass) | could not be read | passes | `not readable` |
| 0 (pass) | `test` still pending | passes, without waiting | empty (`remote_ci_pending` holds `test`) |
| 10 (remote) | all passed | passes | not reported |
| 10 (remote) | `test` failed | stops | not reported |
| 1 (fail) | any | stops | not reported |
| 2 (timeout) | any | stops | not reported |
| 3 (not configured) | any | stops | not reported |
| 4 (error) | any | stops | not reported |
| any other code | any | stops | not reported |

#### Scenario: Checks that take longer than the wait

- **GIVEN** a repository whose `ci.remote_wait_seconds` is 5400
- **WHEN** the close stage waits for a check that ends after 34 minutes
- **THEN** it does not stop for the wait

##### Example: how long the close stage waits for remote checks

| `ci.remote_wait_seconds` | `--ci-timeout` | Wait in seconds |
| --- | --- | --- |
| not set | not given | 3600 |
| 5400 | not given | 5400 |
| 5400 | 420 | 420 |

#### Scenario: The PR head moved after verify

- **GIVEN** the verify report names commit `abc…` as reviewed
- **AND** a new commit was pushed to the PR branch afterwards
- **WHEN** the guardrails run
- **THEN** guardrail 1 reports that the reviewed commit is not the PR head and `idd-all` does not merge

#### Scenario: A report posted by another account

- **GIVEN** the newest `## Verify: #<N>` comment that says PASS was posted by an account other than the one running the session, after the run began
- **WHEN** the guardrails run
- **THEN** that comment is not read as the verify report, and `idd-all` does not merge (another account's comment after the run began stops the run on its own)

#### Scenario: A PR-mode verify report posted during the CI wait

- **GIVEN** the account running the session posted `## Verify (via PR #<P>)` on the issue after the run's own `## Verify: #<N>` report
- **WHEN** the guardrails run
- **THEN** the gate reports `unparseable` (the newest verify comment is not a `## Verify: #<N>` report) and `idd-all` does not merge

#### Scenario: The default branch moves during the CI wait

- **GIVEN** another PR landed on the default branch while the close stage waited for CI
- **WHEN** the close stage checks again right before merging
- **THEN** the branch is behind the default branch and `idd-all` does not merge

#### Scenario: A serious finding filed as out of scope

- **GIVEN** the verify report says PASS and lists a HIGH finding with Action `Follow-up`
- **WHEN** the guardrails run
- **THEN** `idd-all` does not merge and the run report says a person agrees before a serious finding is left for later

#### Scenario: A verify report edited after it was posted

- **GIVEN** the newest verify report said FAIL when it was posted and was later edited to say PASS
- **WHEN** the guardrails run
- **THEN** the gate reports `unparseable` and `idd-all` does not merge

#### Scenario: A finding the orchestrator rejected

- **GIVEN** the verify report says PASS and marks one finding `Rejected`
- **WHEN** the guardrails run
- **THEN** `idd-all` does not merge and the run report says a person decides whether the rejected finding stands

#### Scenario: A commit body would auto-close the issue

- **GIVEN** the verify gate reports `clean`
- **AND** one commit body on the branch contains a close keyword adjacent to the issue reference
- **WHEN** the guardrails run
- **THEN** `idd-all` does not merge and the run report names the auto-close trap guardrail and the commit
