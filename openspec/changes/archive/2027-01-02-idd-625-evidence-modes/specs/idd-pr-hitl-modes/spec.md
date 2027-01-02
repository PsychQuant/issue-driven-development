## MODIFIED Requirements

### Requirement: Merge guardrails gate every automatic merge

Before an automatic merge, `idd-all` SHALL check, in order: the PR's branch is not behind the default branch and does not change `.github/workflows` or `.github/actions`; the newest verify comment this account posted on the issue since the run began is a `## Verify: #<N>` report that was not edited after it was posted and is not hidden, the gate reports `clean` for it with no `Rejected` finding, no Follow-up finding of severity CRITICAL, HIGH, P0 or P1, and no sign of a degraded verify (`process_gaps`), and its reviewed range runs from the merge base of the default branch and the PR head to the PR head; every commit in that range references the issue as `#<N>` or brings nothing of its own into the squash (requirement "Commits whose changes are already on the default branch do not stop the merge"); after the CI wait and right before the merge, the default branch SHALL be fetched again and the branch, publishing, CI-edit, merge-queue and verify-gate checks SHALL run again; the local CI gate (`idd-ci-gate.sh run --commit <verified head>`, capability `local-ci-gate`) exits 0, or it exits 10 (remote mode) and every check reported by `gh pr checks` has succeeded (or the local CI gate stands in for checks that GitHub never started, requirement "A remote check that never started is not a failed check"), waiting for pending checks at most as long as `ci.remote_wait_seconds` says (an hour when it is not set; `--ci-timeout` of the call wins) and naming those still pending in the result as `remote_ci_pending`, accepting a result only after the set of checks has stayed unchanged for a 90-second grace period, requiring at least one `pull_request` check when a workflow runs on every pull request, and treating a PR with no checks as passing only when no such workflow exists; any other exit code of the gate (1 fail, 2 timeout, 3 not configured, 4 error, or a code outside the list) SHALL stop the close stage; when the gate exits 0, the close stage SHALL read the PR's remote checks once without waiting, SHALL put the names of failed or cancelled ones in its result as `remote_ci_failed` (with the reason GitHub gives for one that never started) and of pending ones as `remote_ci_pending` (`remote_ci_failed` reads `not readable` when the checks could not be read), and SHALL NOT stop on any of them; the PR body has no closing reference and no commit subject or body (read from local git over the reviewed range, not from a capped list) carries a `close`, `fix`, or `resolve` keyword before an issue reference (`#<digits>`, `owner/repo#<digits>`, or an issue or pull-request URL, a preceding hyphen or slash included); and the squash subject and body that `idd-all` composes reference the issue only as `Refs #<N>` and pass the same scan; and for an issue that asks for a source behind every statement, no row of its table `### Unsourced claims` is open, looked at when the close stage starts and again right before the merge (capability `evidence-modes`). The PR SHALL come from this repository (not a fork) and the default branch SHALL have no merge queue. The merge SHALL be pinned to the verified head commit (`--match-head-commit`), and `idd-all` SHALL confirm that the PR is `MERGED` with a merge commit before invoking `/idd-close`; a PR still open after the merge call SHALL have auto-merge disabled and the run SHALL stop, and a merge it cannot confirm SHALL be reported as possibly merged. If any check fails, `idd-all` SHALL NOT merge, SHALL stop at verified, and SHALL name the failed guardrail in the run report.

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
### Requirement: A run that names its issue goes on from a diagnosis that still holds

At the start of Phase 2, `/idd-all #N` SHALL run `scripts/diagnosis-resume.py check` and SHALL leave out `idd-diagnose` only when it exits 0. On every other exit code it SHALL run `idd-diagnose`, as before. The check SHALL exit 0 only when all of these hold; what does not hold, cannot be read or cannot be told apart SHALL mean that the issue is diagnosed again:

1. the newest Diagnosis by an author who counts (capability `actionability-gate`, one rule decides which comment is the Diagnosis) carries exactly one stamp, `<!-- idd:diagnosed-body sha256=… -->`, outside any code block;
2. it is of a meeting, or its Complexity names a tier;
3. its `### Type` is the one `idd-diagnose` would write from the labels and the body as they are now (`issue-labels.py type-signals`; a `meeting` of the body only when the author of the issue is `OWNER`, `MEMBER` or `COLLABORATOR`; without any signal, any type but `meeting`), and the labels are not of two types;
4. the digest of the stamp is the one of the issue body as it is now, without its `## Current Status` block and without the heading and the table of `### Unsourced claims` (capability `evidence-modes`), whose rows IDD itself adds and settles, but with the mark that says that something else than `idd-update` changed an earlier one (capability `append-vs-modify-discipline`); for a body `idd-update` does not write, all of it but that table is compared;
5. the `## Current Status` block, when there is one, agrees with its seal (same capability);
6. `clarity-gate.py` does not refuse the body;
7. no Closing Summary by an author who counts stands in the comment of the Diagnosis or in a later one, as a heading of any level outside a code block, a quote or a list, and whatever comments follow it;
8. the issue is open, and was not opened again at or after the time of the Diagnosis. The events of the issue SHALL be read when the issue says that it was opened again, or does not say; when it says so and no such event is found, the condition does not hold;
9. the run names its issue. In the folder of an issue of a rest run (capability `idd-all-rest`) every issue is diagnosed, as before.

`idd-diagnose` SHALL take the digest before it reads the issue, and SHALL write the stamp right below the heading of its Diagnosis comment as its last step before `idd-update`, after the confirmation; a digest it lost SHALL NOT be taken again. It SHALL NOT write a stamp when the comment cannot be read or `access` for the repository is not `write`, and SHALL go on without it. The other text of the comment SHALL stay as it is.

The phase the issue is in SHALL be taken from the newest trusted comment of a phase, not from the `**Phase**` field of the body; when the two disagree, the check SHALL say so. Apart from a Closing Summary, a comment SHALL count as one of a phase only when it opens with the heading in the exact form the skills write.

When it exits 0 the check SHALL print, in this order: how many days old the Diagnosis is and how many commits came to the default branch since, or that this cannot be told; the text of the Diagnosis; the address of every later comment by an author who counts, with the text of the newest Verify and of each one that is neither a comment of a phase nor the dashboard; and of the later comments by other accounts only their number and the author and address of the newest 20. Each line of a text SHALL be indented, so that it cannot pass for a line of the check. Neither the age of the Diagnosis, nor a new title, nor a change of the code, nor a comment other than one the conditions name makes the run diagnose again.

After the check exits 0, and before Phase 3, the block SHALL make sure that the files of the issue are in the directory of the run: `process-attachments.sh` `check` and `verify`, and `download` when either answers 1. When one of them answers anything else than 0 in the end, the issue SHALL be diagnosed again. The last line of the block gives the exit code that counts; without a last line that gives 0, the issue SHALL be diagnosed again. Phase 3 SHALL take up the findings of the printed Verify first.

Every check after the diagnosis SHALL run whether the diagnosis was made in this run or not: the actionability gate, the guard of a run without a branch (capability `meeting-issue-type`), and in a cloud session the check of the premise, which reads the score the Diagnosis gave when it was made, whatever its age. The check SHALL read GitHub through REST only and SHALL write nothing.

#### Scenario: a second run on an issue that was diagnosed

- **GIVEN** #7, whose diagnosis `idd-diagnose` finished and whose body `idd-update` wrote after it
- **WHEN** `/idd-all #7` reaches Phase 2
- **THEN** it diagnoses the issue again only when the row says so

##### Example: what happened after the diagnosis

| After the diagnosis | Phase 2 |
| --- | --- |
| nothing | goes on from it |
| `idd-update` wrote `implemented`, `needs-fix` or `verified` | goes on from it |
| the body was saved with other line ends, no word changed | goes on from it |
| comments were added | goes on from it, names each, and prints the text of a trusted comment that belongs to no phase |
| a verify that failed was posted | goes on from it, and prints that Verify |
| a trusted member posted `## Verify the root cause first` | goes on from it, and prints that comment |
| 25 comments by an account that cannot write were added | goes on from it, and prints their number and the address of 20 of them |
| an account that cannot write posted a `## Diagnosis` | goes on from the trusted one |
| a word of the Expected was changed, and `idd-update` ran after that or did not | diagnoses again |
| a section or a line was added below Current Status, and `idd-update` ran after that, once or twice, or did not | diagnoses again |
| the same, and the issue was diagnosed after it | goes on from the new Diagnosis |
| the label `meeting` was set, alone or next to `bug` | diagnoses again |
| a person wrote a blocker into Current Status | diagnoses again |
| Current Status was written by an `idd-update` that makes no seal | diagnoses again |
| `idd-clarify` added its table | diagnoses again |
| a trusted member posted a `## Diagnosis` without a stamp | diagnoses again |
| the issue was closed with a Closing Summary and opened again, whatever comments followed | diagnoses again |
| a `### Closing Summary` stands in an Implementation Complete | diagnoses again |
| the issue was closed without a summary and opened again | diagnoses again |
| the issue was opened again before the Diagnosis | goes on from it |
| the events of an issue that was opened again cannot be read | diagnoses again |
| the files of the issue are not in the directory of the run | fetches them and goes on from it |
| the files of the issue cannot be fetched | diagnoses again |
| the comments or the body cannot be read | diagnoses again |

##### Example: rows of the table of claims without a source

| After the digest was taken | Phase 2 |
| --- | --- |
| `idd-diagnose` added the table with a row, and made its comment | goes on from it |
| a row was added and one was settled, and `idd-update` ran after that | goes on from it |
| a sentence was added below the table | diagnoses again |

##### Example: the diagnosis itself

| The newest trusted Diagnosis | Phase 2 |
| --- | --- |
| there is none, or only one by an account that cannot write, with a stamp that agrees | diagnoses again |
| it was broken off before its last step | diagnoses again |
| it has no Complexity, or one that defers (`Simple when triggered`) | diagnoses again |
| it is of a meeting, with or without a Complexity | goes on from it |
| its stamp stands in a code block | diagnoses again |

#### Scenario: the Phase field and the newest comment disagree

- **GIVEN** #7 with a finished diagnosis and a body that did not change
- **WHEN** the newest trusted comment and the `**Phase**` field are those of the row
- **THEN** the comment counts, and the check says when they disagree

##### Example: the Phase field against the newest comment

| Phase field | Newest trusted comment | Phase 2 | Says that they disagree |
| --- | --- | --- | --- |
| `diagnosed` | the Diagnosis | goes on | no |
| `created` | the Diagnosis | goes on | yes |
| `diagnosed` | `## Implementation Complete` | goes on | yes |
| `needs-fix` | `## Verify: #7` | goes on | no |
| `diagnosed` | `## Closing Summary` | diagnoses again | yes |
| `diagnosed` | none of a phase | diagnoses again | no |
