## ADDED Requirements

### Requirement: A remote check that never started is not a failed check

A failed or cancelled check that `gh pr checks` lists SHALL count as never started only when GitHub itself shows it, by all of these (a closed list):

1. the check comes from a workflow run (it has an event) and its link is a job of GitHub Actions in this repository;
2. that job is the check's: the same name, the commit about to be merged, the workflow run of the link, completed, and the conclusion the check shows;
3. the job has no step (its list of steps is there and empty);
4. an annotation of the job's check run begins with `The job was not acquired by Runner of type <type> even after multiple attempts` or with `The job was not started because <reason>`.

In every other case, including an answer that cannot be read, the check SHALL count as failed. A short duration and a cancellation SHALL NOT be evidence. Of the annotation only plain words of that sentence SHALL be passed on.

`gh pr checks` lists one run of each check, the newest, so a job that failed, was run again and then never started reads as never started alone. When a check never started, the close stage SHALL therefore read every check run of the commit (`repos/<repo>/commits/<sha>/check-runs` with `filter=all`, every page). A check whose newest run neither passed nor is still running, one that is skipped now or not listed any more included, SHALL count as failed when any of these holds (a closed list):

1. a check run of its name on this commit ended in any way other than `success`, `skipped` or `neutral`, and is not itself one that GitHub never started by the list above;
2. the run state records that the close stage of this run saw it fail on this commit (`ci_failures`);
3. it never started, and the list of the check runs cannot be read whole (a page fails, the number of runs is not the number GitHub gives, or the run of the check is not in it).

An earlier run that has not ended SHALL be waited for like a pending check.

A name does not say which job it is: two jobs of a workflow, the jobs of a matrix and two workflow files can share one, and `gh pr checks` lists one entry for each name, workflow name and event. So for a check whose listed runs all passed, every other check run of its name on this commit SHALL be judged as well, unless a pass clears it. A pass clears a run only when the API shows that the same job was run again, by all of these (a closed list):

1. in the newest attempt of a workflow run (`run_attempt` of `actions/jobs/<id>`) every job of the name ended in `success`, and they are at least as many as in the attempt of the run to clear;
2. that attempt is a later one of the same workflow run, or belongs to another workflow run of the same workflow, event and branch with a higher number (`workflow_id`, `event`, `head_branch` and `run_number` of `actions/runs/<id>`).

What cannot be read clears nothing. A run that no pass clears SHALL count as failed when it ended in any way other than `success`, `skipped` or `neutral`, as never started when GitHub never started it by the list above, and as pending when it has not ended. All this is read only when a listed check never started; without one the list of `gh pr checks` decides, as before.

A job that needs one that never started is skipped, and GitHub does not say whether a job was skipped for that or by its own condition. The skipped checks of the workflow runs of the jobs that never started (and those whose link names no workflow run) SHALL be named with them, as skipped and perhaps because of that; they SHALL NOT count as failed for being skipped.

In remote mode (the gate exits 10):

- one check that counts as failed SHALL stop the close stage as before, and the reason SHALL name the failed checks and, apart from them, the ones that never started;
- when every check that did not pass never started, the close stage SHALL wait for the other checks as for a set without failures. It SHALL then ask the gate for local mode (`--mode local`, capability `local-ci-gate`). With a configured command the gate SHALL run on the same commit and its exit code decides: 0 passes the guardrail, anything else stops the close stage. A pass that the gate stored for this commit on an earlier try of this run SHALL count in place of running it (requirement "The close stage accepts the gate's stored pass for the same commit and command" of `local-ci-gate`). The result SHALL say in `ci` which checks did not start, with the reason, and that the local gate decided. Without a command the close stage SHALL stop, and the reason SHALL hold what GitHub says, the command that runs the jobs again, that a reason such as a failed payment has to be put right first, and how to set `ci.command`;
- right before a merge that rests on that local gate the remote checks SHALL be read once more, and the close stage SHALL NOT merge when a check counts as failed, is pending or is in a state it does not know, when a job that had not started is not among the jobs that did not start any more (it was run again, whatever came of it: a job that needs it can still read as skipped before its own new run is there), or when the checks cannot be read or none is reported any more. The stage can then run again (`rerun` is `anytime`) and decides by what it reads;
- when GitHub refuses a merge that rests on that local gate, the reason SHALL hold the command that runs the jobs again, because a rule of the branch can require those checks.

A stop because checks never started SHALL NOT be recorded as a CI failure of the commit. `idd-all` SHALL NOT run a job on GitHub again by itself.

In local mode the remote checks do not decide; an entry of `remote_ci_failed` for a check that never started SHALL say so, with the reason.

#### Scenario: GitHub never started the only check that did not pass

- **GIVEN** `ci.mode` is `remote`, `ci.command` is set, and the job of the check `bash32` ended as cancelled with no step and the annotation that no runner acquired it
- **AND** every other check passed
- **WHEN** the close stage runs the CI guardrail
- **THEN** the local CI gate runs on the same commit and decides, and the result says that `bash32` did not start and why

#### Scenario: One check never started and one failed

- **GIVEN** the same, and a check `suites` whose job ran and failed
- **WHEN** the close stage runs the CI guardrail
- **THEN** it stops with `failed: suites`, names `bash32` as not started, and does not run the local CI gate

##### Example: checks that never started

| Checks that did not pass (`ci.mode` is `remote`) | `ci.command` | Close stage | `rerun` |
| --- | --- | --- | --- |
| `bash32` never started | set, the gate passes | merged; `ci` and `remote_ci_failed` say that it did not start | — |
| `bash32` never started | set, the gate fails or times out | stopped | `person` |
| `bash32` never started | set, the gate ends with an error | stopped | `anytime` |
| `bash32` never started | not set | stopped: did not start, with `gh run rerun <run> --failed` | `anytime` |
| `bash32` never started, `deploy` of the same workflow run is skipped | set, the gate passes | merged; `ci` names `deploy` as skipped, perhaps because of that | — |
| two jobs not started because a payment failed | not set | stopped: did not start; put it right first, then run again | `anytime` |
| `bash32` never started, `suites` failed | set | stopped: failed `suites`; the local gate does not run | `person` |
| `bash32` never started, `suites` still running and then failed | set | stopped: failed `suites`; the local gate does not run | `person` |
| `bash32` cancelled by a person, or for a newer run | set | stopped: failed `bash32` | `person` |
| `bash32` with no step, its annotations cannot be read | set | stopped: failed `bash32` | `person` |
| `bash32` took two seconds, and its link is no job | set | stopped: failed `bash32` | `person` |
| `bash32` never started, the gate passes, `bash32` was run again meanwhile and failed, passed, or never started again | set | stopped: the remote checks have changed | `anytime` |
| `setup` never started, the gate passes, `setup` was run again meanwhile and passed, `tests`, which needs it, still reads as skipped | set | stopped: the remote checks have changed | `anytime` |

#### Scenario: A rerun that never started hides a failure

- **GIVEN** a commit on which the job of `bash32` ran and failed, and somebody ran it again on GitHub
- **AND** the second run ended as cancelled because no runner acquired it, so `gh pr checks` lists only that one
- **WHEN** the close stage runs the CI guardrail
- **THEN** it stops with `failed: bash32`, says that an earlier run of it failed, and does not run the local CI gate

##### Example: what the newest run of a check hides

| Earlier check runs of the commit | Newest run | Close stage (`ci.command` is set and passes) |
| --- | --- | --- |
| `bash32` failed, timed out, or was cancelled by a person | `bash32` never started | stopped: failed `bash32` |
| `bash32` never started, or passed, or was skipped | `bash32` never started | merged |
| `deploy` failed | `bash32` never started, `deploy` skipped or not listed | stopped: failed `deploy` |
| `suites` failed | `bash32` never started, `suites` passed in a later attempt of the same workflow run | merged |
| `suites` failed | `bash32` never started, `suites` still running | waits for `suites`, whose new run decides |
| `bash32` still running | `bash32` never started | waits; stopped at the time limit, `rerun` is `anytime` |
| none listed, and this run recorded `failed: bash32` for the commit | `bash32` never started, `--retry yes` | stopped: failed `bash32` |
| the list cannot be read whole | `bash32` never started | stopped: failed `bash32` |

#### Scenario: A pass hides a job of the same name

- **GIVEN** two jobs named `build` in one workflow run, of which one failed and the other, started later, passed, so `gh pr checks` lists only the pass
- **AND** `bash32` never started
- **WHEN** the close stage runs the CI guardrail
- **THEN** it stops with `failed: build`, says that another run of that name failed, and does not run the local CI gate

##### Example: what a pass of the same name clears

`bash32` never started, `gh pr checks` lists `build` as passed, and `ci.command` is set and passes.

| Other check runs of the name `build` | Close stage |
| --- | --- |
| failed, in the same attempt as the pass or in a later one | stopped: failed `build` |
| failed, and the pass is of a later attempt of the same workflow run | merged |
| two failed, and in the later attempt one passed and the other failed, was skipped or is not there | stopped: failed `build` |
| two failed, and both passed in the later attempt | merged |
| failed, in an older run of the same workflow, event and branch | merged |
| failed, in a newer run of the workflow, or in a run of another workflow, event or branch | stopped: failed `build` |
| failed, and one of the two jobs, or their workflow runs, cannot be read | stopped: failed `build` |
| never started, in the same attempt as the pass | merged; `ci` names `build` as not started too |
| still running | waits; stopped at the time limit |

#### Scenario: The branch requires a check that never started

- **GIVEN** a merge that rests on the local CI gate because `bash32` never started
- **WHEN** GitHub refuses the merge
- **THEN** the reason holds `gh run rerun <run> --failed`, no failure is recorded against the commit, and the next try does not run the local CI gate again

##### Example: GitHub refuses a merge that rests on the local CI gate

| Try | Stored pass of the local gate | Close stage |
| --- | --- | --- |
| first, GitHub refuses the merge | none | stopped; the reason says how to run `bash32` again |
| next, `bash32` still not started | of this commit and command, from this run | the gate does not run again |
| next | of another command | the gate runs and decides |

#### Scenario: GitHub never started a job that others need

- **WHEN** `bash32` never started and `deploy`, a job of the same workflow run, is skipped
- **THEN** the reason or the `ci` field of the result names `deploy` as skipped, perhaps because of that

---
## MODIFIED Requirements

### Requirement: Merge guardrails gate every automatic merge

Before an automatic merge, `idd-all` SHALL check, in order: the PR's branch is not behind the default branch and does not change `.github/workflows` or `.github/actions`; the newest verify comment this account posted on the issue since the run began is a `## Verify: #<N>` report that was not edited after it was posted and is not hidden, the gate reports `clean` for it with no `Rejected` finding, no Follow-up finding of severity CRITICAL, HIGH, P0 or P1, and no sign of a degraded verify (`process_gaps`), and its reviewed range runs from the merge base of the default branch and the PR head to the PR head; every commit in that range references the issue as `#<N>` or brings nothing of its own into the squash (requirement "Commits whose changes are already on the default branch do not stop the merge"); after the CI wait and right before the merge, the default branch SHALL be fetched again and the branch, publishing, CI-edit, merge-queue and verify-gate checks SHALL run again; the local CI gate (`idd-ci-gate.sh run --commit <verified head>`, capability `local-ci-gate`) exits 0, or it exits 10 (remote mode) and every check reported by `gh pr checks` has succeeded (or the local CI gate stands in for checks that GitHub never started, requirement "A remote check that never started is not a failed check"), waiting for pending checks at most as long as `ci.remote_wait_seconds` says (an hour when it is not set; `--ci-timeout` of the call wins) and naming those still pending in the result as `remote_ci_pending`, accepting a result only after the set of checks has stayed unchanged for a 90-second grace period, requiring at least one `pull_request` check when a workflow runs on every pull request, and treating a PR with no checks as passing only when no such workflow exists; any other exit code of the gate (1 fail, 2 timeout, 3 not configured, 4 error, or a code outside the list) SHALL stop the close stage; when the gate exits 0, the close stage SHALL read the PR's remote checks once without waiting, SHALL put the names of failed or cancelled ones in its result as `remote_ci_failed` (with the reason GitHub gives for one that never started) and of pending ones as `remote_ci_pending` (`remote_ci_failed` reads `not readable` when the checks could not be read), and SHALL NOT stop on any of them; the PR body has no closing reference and no commit subject or body (read from local git over the reviewed range, not from a capped list) carries a `close`, `fix`, or `resolve` keyword before an issue reference (`#<digits>`, `owner/repo#<digits>`, or an issue or pull-request URL, a preceding hyphen or slash included); and the squash subject and body that `idd-all` composes reference the issue only as `Refs #<N>` and pass the same scan. The PR SHALL come from this repository (not a fork) and the default branch SHALL have no merge queue. The merge SHALL be pinned to the verified head commit (`--match-head-commit`), and `idd-all` SHALL confirm that the PR is `MERGED` with a merge commit before invoking `/idd-close`; a PR still open after the merge call SHALL have auto-merge disabled and the run SHALL stop, and a merge it cannot confirm SHALL be reported as possibly merged. If any check fails, `idd-all` SHALL NOT merge, SHALL stop at verified, and SHALL name the failed guardrail in the run report.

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
| 10 (remote) | `test` never started, everything else passed | the local CI gate decides when `ci.command` is set, else stops | with the local gate: `test`, with the reason it did not start |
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

---
### Requirement: The close stage can run again on the same commit

At the end of a run Phase 6 SHALL keep the run-state record and the result of a run that names its issue, carries neither `--review` nor `--in-chain`, and merged or pushed nothing; it SHALL remove them otherwise, and the next `/idd-all` of the issue SHALL remove them when it starts. While the record is not too old, `close-stage.py run` SHALL be able to run again on it: every check SHALL be made again, the verify report of the run still counts, and no new verify round is needed while the head of the branch is the reviewed commit.

When the CI guardrail fails on a commit (the local gate ends with fail or timeout, or a remote check failed), the close stage SHALL record the failure for that commit in the run state, and SHALL NOT check that commit again unless `run` carries `--retry yes`, which `idd-all` SHALL pass only when a person asked for another try. The person's word SHALL hold until the next failure of that commit: an attempt that ended only because the checks had not finished goes on without `--retry yes`. Only one close stage SHALL run for an issue in a clone at a time: a second call SHALL stop, change nothing and write no result. Right before the merge or the push the close stage SHALL read the record again and SHALL stop when it holds a failure of the commit that was not there when the stage looked. A stop that says nothing about the commit (the checks had not ended, GitHub never started those that did not pass, the gate has no command, the gate could not run) SHALL NOT be recorded as a failure, and the stage can run again without a person's word. The result SHALL say which it is (`rerun`: `person` or `anytime`), which attempt on the commit it was (`ci_attempt`), and the earlier failures (`ci_earlier_failures`); the closing summary SHALL list every attempt.

#### Scenario: A flaky test fails the close stage once

- **GIVEN** a run whose verify is clean and whose local CI gate failed in the close stage
- **WHEN** a person asks for another try and the gate passes
- **THEN** the same commit is merged without a new verify round, and the result says it was the second attempt

##### Example: running the close stage again on the same commit

| First result | Next call | Result |
| --- | --- | --- |
| the local gate fails | `run` | stopped: a person asks for it; the gate does not run |
| the local gate fails | `run --retry yes`, the gate passes | merged, `ci_attempt` 2 |
| a remote check failed | — | `rerun` is `person` |
| a remote check still pending | `run` after it passed | merged |
| the only check that did not pass never started, no `ci.command` | `run` after it was run again on GitHub and passed | merged, without `--retry yes` |
| the local gate fails, `run --retry yes` ends while a check is pending | `run` after it passed | merged |
| the local gate fails, `run --retry yes` fails too | `run` | stopped: a person asks for it |
| a failure is recorded by something else during the CI wait | — | stopped |
| the stage is waiting for CI | a second `run` | the second stops, one merge |
| the gate has no command | — | `rerun` is `anytime` |
| the local gate fails, then a new commit with its own report | `run` | merged |

---
### Requirement: Run report states what was done and how to undo it

When `idd-all` merges, pushes, or closes, its Phase 6 report SHALL start with `Done:` and list the actual merge commit or pushed commits, the closed issue with a link to its closing summary, the number of changed files with added and deleted lines, the follow-up issues filed, the recorded residue, the outcome of distribution sync, and which verify reviewers ran and which were missing. It SHALL also state, each only when it is not zero or empty: the number of LOW In-scope fix findings the merge did not wait for (`low_in_scope`) with the follow-up issue that lists them, the number of comments whose Proposed Corrections were not applied (`proposed_corrections`), and the remote checks that failed, are still running or could not be read while local CI passed (`remote_ci_failed`, `remote_ci_pending`). An entry of `remote_ci_failed` that says the check did not start SHALL be reported as not started, with its reason, and not as failed; when the local CI gate decided in place of such checks (the `ci` field of the result says so), the report SHALL say that too. It SHALL end with an `Undo:` section containing `gh issue reopen <N>` and `git revert <sha>`. When the run stops before closing, the report SHALL list only the steps actually done and add a `Stopped:` line naming the guardrail or close stop point and its verbatim reason.

#### Scenario: Successful run report

- **WHEN** a PR-mode run merges PR 412 as commit `abc1234` and closes issue 405
- **THEN** the report contains `merged PR #412`, `abc1234`, `closed #405`, the closing summary link, and the lines `gh issue reopen 405` and `git revert abc1234`

#### Scenario: A merge that left LOW findings and a failed remote check

- **WHEN** a run merges with `low_in_scope` 2, `proposed_corrections` 0 and `remote_ci_failed` naming `lint`
- **THEN** the report says two LOW in-scope findings were not fixed and names the follow-up issue that lists them, says the remote check `lint` failed while local CI passed, and has no line about Proposed Corrections

#### Scenario: A merge past a check that never started

- **WHEN** a run merges in remote mode because the local CI gate stood in for the check `bash32`, which GitHub never started
- **THEN** the report says that `bash32` did not start, with the reason GitHub gives, that the local CI gate decided instead, and does not say that it failed

#### Scenario: Run stopped at a guardrail

- **WHEN** a run stops because the verify gate reported `unparseable`
- **THEN** the report contains no `merged` or `closed` line and contains `Stopped:` with the gate's reason
