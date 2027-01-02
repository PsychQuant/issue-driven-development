## MODIFIED Requirements

### Requirement: The close stage stops when someone else became involved

The close stage SHALL stop at verified when any of these holds (a closed list). After the run began (the creation time of its run state): an account other than the one running the session, and not a bot, posted or edited a comment on the issue, edited the issue body, added or removed a label, changed the title, or closed or reopened the issue; a comment on the issue by any account other than the one running the session was deleted. A run can go by a Diagnosis that is older than itself (requirement "A run that names its issue goes on from a diagnosis that still holds"): for the deletion of a comment, and for nothing else in this list, the time the run began SHALL be replaced by the time the earliest trusted Diagnosis that is still on the issue was posted, when that is older. A later Diagnosis does not move it: `idd-diagnose` reads every comment, the earlier Diagnoses included, so a Diagnosis written from a comment can steer the next one after that comment is gone. A deletion before the run began therefore stops the close stage also when the issue was diagnosed in full after it, and the reason SHALL say when the comment was deleted and when that earliest Diagnosis was posted. A time of a trusted Diagnosis that cannot be read SHALL stop the close stage. This is checked when the close stage starts and again right before the merge or the push, so that no deletion falls between a check and the merge. At the close stage: the issue is not OPEN; the PR was not opened by the account running the session; the PR is a draft or its review decision is `CHANGES_REQUESTED`; the PR has a comment or a review from an account that is not a bot, or a label, title or state change by another account that is not a bot, or a description edit by another account; or any of these histories holds more entries than one read returns, so that entries after the time from which it is read could be missed. For a history read with a type filter (the issue's and the PR's timeline events), the count compared with the entries read SHALL be the number of entries that match the filter (GraphQL `filteredCount`), not the number of all entries of that history (`totalCount`, which also counts commits and comments), and an answer without that count SHALL stop the close stage. When the issue has more such events than one read returns, the deleted comments SHALL be read once more alone, so that other events do not hide one; that history is then the one the time of the earliest Diagnosis applies to. The PR checks SHALL run after the CI wait, right before the merge. The run read the issue when it started; anything that arrives later is intent it never read, and a comment deleted after diagnose read it may have steered the work.

#### Scenario: A teammate comments during the run

- **GIVEN** the verify gate reports `clean`
- **AND** an account with write access commented on the issue after the run began
- **WHEN** the close stage runs
- **THEN** `idd-all` neither merges nor closes, and the report names that account under `Stopped:`

#### Scenario: An outsider deletes a comment after diagnose

- **GIVEN** an account without write access commented, diagnose read the comment, and the account deleted it before the close stage
- **WHEN** the close stage runs
- **THEN** `idd-all` neither merges nor closes, because a comment was deleted after the run began

#### Scenario: An outsider deletes a comment before the run begins

- **GIVEN** an account without write access commented, the Diagnosis was made and posted, and the account deleted the comment
- **WHEN** a later `/idd-all #N` goes on from that Diagnosis and its close stage runs
- **THEN** `idd-all` neither merges nor closes, and the reason says that a comment was deleted after the earliest Diagnosis on the issue was posted

#### Scenario: An outsider deletes a comment between two Diagnoses

- **GIVEN** a Diagnosis written from the comment of an account without write access, that comment deleted, and a second Diagnosis posted after that, before the run or by it
- **WHEN** the close stage runs
- **THEN** `idd-all` neither merges nor closes, because the second Diagnosis was made with the first in view

##### Example: a comment deleted before the run began

The run began on 2026-12-25; the only trusted Diagnosis is of 2026-01-01 unless the row says otherwise.

| Event on the issue | Result |
| --- | --- |
| a comment of another account, or of one GitHub does not name, deleted on 2026-01-02 | stopped |
| the same, which GitHub shows only right before the merge | stopped |
| the same, and a second Diagnosis was posted after the deletion, before the run or by it | stopped |
| a comment of another account deleted on 2025-12-31, and two Diagnoses after that | not stopped |
| a comment of another account deleted on 2025-12-20, and a Diagnosis of a teammate of 2025-12-01 as well | stopped |
| a comment of another account deleted in 2020 | not stopped |
| a comment of this account deleted on 2026-01-02 | not stopped |
| a label added by another account on 2026-01-02 | not stopped |

#### Scenario: The issue is closed during the run

- **GIVEN** a maintainer closed the issue as not planned while the close stage waited for CI
- **WHEN** the close stage checks right before merging
- **THEN** `idd-all` does not merge

#### Scenario: Changes requested on the PR during the CI wait

- **GIVEN** a reviewer requested changes on the PR while the close stage waited for CI
- **WHEN** the close stage checks the PR right before merging
- **THEN** `idd-all` does not merge

#### Scenario: A PR whose only timeline entries are its commits

- **GIVEN** a PR with one commit and no label, title or state event, so that GitHub answers the filtered timeline read with `totalCount` 1, `filteredCount` 0 and no nodes (the answer recorded from a sandbox PR on 2026-11-10)
- **WHEN** the close stage checks the PR
- **THEN** the timeline does not stop the run

##### Example: timeline answers and the result

| Read | `totalCount` | `filteredCount` | Nodes read | Oldest node read | Result |
| --- | --- | --- | --- | --- | --- |
| PR timeline, one commit only | 1 | 0 | 0 | — | not stopped |
| PR timeline, 16 entries, one of them a close event | 16 | 1 | 1 | — | judged by that node |
| PR timeline, more matching events than read | 150 | 150 | 100 | — | stopped |
| issue timeline, more matching events than read | 150 | 150 | 100 | after the run began | stopped |
| issue timeline, more matching events than read | 150 | 150 | 100 | before the run began | judged by the nodes read; the deleted comments are read alone |
| the deleted comments alone, more than read | 150 | 150 | 100 | after the earliest Diagnosis | stopped |
| the deleted comments alone, more than read | 150 | 150 | 100 | before the run began and before that Diagnosis | judged by the nodes read |
| either timeline, no `filteredCount` in the answer | 1 | absent | 0 | — | stopped |

### Requirement: A remote check that never started is not a failed check

A failed or cancelled check that `gh pr checks` lists SHALL count as never started only when GitHub itself shows it, by all of these (a closed list):

1. the check comes from a workflow run (it has an event) and its link is a job of GitHub Actions in this repository;
2. that job is the check's: the same name, the commit about to be merged, the workflow run of the link, completed, and the conclusion the check shows;
3. the job has no step (its list of steps is there and empty);
4. an annotation of the job's check run begins with `The job was not acquired by Runner of type <type> even after multiple attempts` or with `The job was not started because <reason>`.

In every other case the check SHALL count as failed; an answer that GitHub did not give is no such case (see below). A short duration and a cancellation SHALL NOT be evidence. Of the annotation only plain words of that sentence SHALL be passed on.

`gh pr checks` lists one run of each check, the newest, so a job that failed, was run again and then never started reads as never started alone. When a check never started, the close stage SHALL therefore read every check run of the commit (`repos/<repo>/commits/<sha>/check-runs` with `filter=all`, every page). A check whose newest run neither passed nor is still running, one that is skipped now or not listed any more included, SHALL count as failed when either of these holds (a closed list):

1. a check run of its name on this commit ended in any way other than `success`, `skipped` or `neutral`, and is not itself one that GitHub never started by the list above;
2. the run state records that the close stage of this run saw it fail on this commit (`ci_failures`).

An earlier run that has not ended SHALL be waited for like a pending check.

A name does not say which job it is: two jobs of a workflow, the jobs of a matrix and two workflow files can share one, and `gh pr checks` lists one entry for each name, workflow name and event. So for a check whose listed runs all passed, every other check run of its name on this commit SHALL be judged as well, unless a pass clears it. A pass clears a run only when the API shows that the same job was run again, by all of these (a closed list):

1. in the newest attempt of a workflow run (`run_attempt` of `actions/jobs/<id>`) every job of the name ended in `success`, and they are at least as many as in the attempt of the run to clear;
2. that attempt is a later one of the same workflow run, or belongs to another workflow run of the same workflow, event and branch with a higher number (`workflow_id`, `event`, `head_branch` and `run_number` of `actions/runs/<id>`).

An answer without one of these fields clears nothing. A run that no pass clears SHALL count as failed when it ended in any way other than `success`, `skipped` or `neutral`, as never started when GitHub never started it by the list above, and as pending when it has not ended. All this is read only when a listed check never started; without one the list of `gh pr checks` decides, as before.

A job that needs one that never started is skipped, and GitHub does not say whether a job was skipped for that or by its own condition. The skipped checks of the workflow runs of the jobs that never started (and those whose link names no workflow run) SHALL be named with them, as skipped and perhaps because of that; they SHALL NOT count as failed for being skipped.

A read that fails says nothing about the commit. When GitHub does not give a job, its annotations or a workflow run this requirement asks for, or the list of the check runs cannot be read whole (a page fails, the number of runs is not the number GitHub gives, or the run of the check is not in it), the check it was asked for is not known. The close stage SHALL then stop in remote mode, name the check as not known, say what GitHub answered (the message of `gh`, with the HTTP status) or what is not whole, and SHALL NOT let the local CI gate stand in; it SHALL NOT record a failure of the commit for it, and the stage can run again without a person's word (`rerun` is `anytime`). When the answer was 403 or 404 and not a rate limit, asking again does not help: the reason SHALL then send the person to the token of `gh`, which has to be able to read Actions and Checks of the repository, in place of only asking to run the stage again. A check that counts as failed in the same look SHALL be recorded, and only that one.

In remote mode (the gate exits 10):

- one check that counts as failed SHALL stop the close stage as before, and the reason SHALL name the failed checks and, apart from them, the ones that never started;
- when every check that did not pass never started, the close stage SHALL wait for the other checks as for a set without failures. It SHALL then ask the gate for local mode (`--mode local`, capability `local-ci-gate`). With a configured command the gate SHALL run on the same commit and its exit code decides: 0 passes the guardrail, anything else stops the close stage. A pass that the gate stored for this commit on an earlier try of this run SHALL count in place of running it (requirement "The close stage accepts the gate's stored pass for the same commit and command" of `local-ci-gate`). The result SHALL say in `ci` which checks did not start, with the reason, and that the local gate decided. Without a command the close stage SHALL stop, and the reason SHALL hold what GitHub says, the command that runs the jobs again, that a reason such as a failed payment has to be put right first, and how to set `ci.command`;
- right before a merge that rests on that local gate the remote checks SHALL be read once more, and the close stage SHALL NOT merge when a check counts as failed, is pending or is in a state it does not know, when a job that had not started is not among the jobs that did not start any more (it was run again, whatever came of it: a job that needs it can still read as skipped before its own new run is there), or when the checks cannot be read or none is reported any more. The stage can then run again (`rerun` is `anytime`) and decides by what it reads;
- when GitHub refuses a merge that rests on that local gate, the reason SHALL hold the command that runs the jobs again, because a rule of the branch can require those checks.

A stop because checks never started SHALL NOT be recorded as a CI failure of the commit. `idd-all` SHALL NOT run a job on GitHub again by itself.

In local mode the remote checks do not decide; an entry of `remote_ci_failed` for a check that never started SHALL say so, with the reason, and one for a check that is not known SHALL say what could not be read.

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
| `bash32` took two seconds, and its link is no job | set | stopped: failed `bash32` | `person` |
| `bash32` never started, the gate passes, `bash32` was run again meanwhile and failed, passed, or never started again | set | stopped: the remote checks have changed | `anytime` |
| `setup` never started, the gate passes, `setup` was run again meanwhile and passed, `tests`, which needs it, still reads as skipped | set | stopped: the remote checks have changed | `anytime` |

#### Scenario: GitHub does not answer about a job that did not start

- **GIVEN** `bash32` never started, `ci.command` is set and passes, and GitHub answers one read about the commit with an error (502)
- **WHEN** the close stage runs the CI guardrail, and runs again when GitHub answers
- **THEN** the first run stops, says that `bash32` is not known and records no failure of the commit
- **AND** the second merges, without `--retry yes`

##### Example: GitHub does not answer about a check

`ci.command` is set and passes.

| What cannot be read | Close stage | Recorded as a failure |
| --- | --- | --- |
| the job of `bash32`, or its annotations | stopped: `bash32` is not known, `rerun` is `anytime` | nothing |
| the job of `bash32`, with 403 or 404 | the same; the reason holds the answer and names the token | nothing |
| the job of `bash32`, with 502, or with 403 for the rate limit | the same; the reason holds the answer and does not name the token | nothing |
| the list of the check runs, or a job or workflow run on it | the same | nothing |
| the job of `bash32`, while `suites` failed | stopped: failed `suites`, `bash32` is not known | `suites` |
| the job of `bash32`, `ci.mode` is `local` | merged; `remote_ci_failed` says what cannot be read | nothing |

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
| the list cannot be read whole | `bash32` never started | stopped: `bash32` is not known |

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
| failed, and one of the two jobs, or their workflow runs, cannot be read | stopped: `bash32` is not known |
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

### Requirement: A decision can merge a round without the cross-model seat

A person's decision SHALL be able to merge a verify round whose only gap is the cross-model seat, left out because its quota was used up. The decision SHALL name that gap: its `Merge decision` line ends in ` without the cross-model seat (its quota was used up)`. `run --accept-report` SHALL then set aside this gap and nothing else of a degraded verify when all of these hold (a closed list):

- the state folder of the clone holds the record that `verify-round.py check` left (`idd-verify`, requirement "A round that lacks only the cross-model seat leaves a record"), and it names the commit and the digest of the text of this report. What the report says about its seats SHALL NOT stand for the record;
- the verify gate, which reads the report again, says `only_quota_gap`.

Without either, and for a decision that does not name the gap, the close stage SHALL stop. The record is read with the approval: when the stage starts and again right before the merge. All other rules of "A person can merge a verify round by a recorded decision" SHALL hold, among them the limit of the severity, the compared severities, Rejected, Needs decision and serious Follow-up findings, the newest report, the commit, CI and other people's involvement; the rules that requirement sets aside MAY be set aside for the same merge, the limit of two rounds among them.

The verify gate SHALL report `only_quota_gap`: true only when the `Round check:` line says `cross-model not run (its quota is used up)`; one line and no other counts reviewers, it reads `R / T reviewers completed` with nothing after it, and R is one less than T; nothing a person sees in the report, code blocks too, says or may say that someone stood in for a reviewer (the words are in `scripts/lib/quotaseat.py`, among them coordinator, self-review, stand-in and Agent failed; a report that uses one of them for something else SHALL be refused as well); and `Process Gaps` stands once in the visible text, as a heading of its own whose section is a list with one item, `codex: cross-model pass incomplete — its quota is used up`, with at most the reset time of the probe after it. It SHALL change neither the status nor `process_gaps`.

An unattended run SHALL NOT be able to decide this: `approval-line --without-cross-model yes --cwd <clone>`, which prints the line, SHALL print nothing while an unattended run is going on in the clone or when that cannot be told, nor in a Claude Code cloud session, and `run --accept-report` stops in each of these as before. It SHALL print nothing without the record either. `idd-comment` SHALL ask for that line only when the person's own words say that the round is merged without the seat.

When the close stage refuses a round that lacks only the cross-model seat, and nobody decided, the reason SHALL say that a person may decide to merge without that seat and where it is written how. A round lacks only that seat when all of these hold (a closed list): the gate says `only_quota_gap`; the report is clean, with the coverage complete and the severities compared, so that no Blocking finding and no In-scope fix finding above LOW is left; it has no In-scope fix finding at all when the run has a stop mode; and it has no Rejected, Needs decision or serious finding. A person can still decide to merge a round with a MEDIUM finding, by "A person can merge a verify round by a recorded decision"; the reason then does not call the seat the only thing missing. It SHALL do so whichever rule stops the round (the degraded verify, the quota that was used up when the run started, the answer of the stop mode), and SHALL NOT for any other round, on the direct-commit path, or for an issue of a rest run. The `Next:` line of `idd-all` SHALL then ask for that decision and SHALL NOT lead to a merge by hand.

`merged_by_decision` SHALL carry `without_cross_model`, what the probe said, and name the gap among the rules set aside. The squash message SHALL say that no cross-model reviewer took part, and `idd-all` SHALL ask `idd-close` to say so in the closing summary.

#### Scenario: The cross-model seat is missing because its quota was used up

- **GIVEN** an unattended run that ended at verified with a clean report, `5 / 6 reviewers completed`, whose cross-model seat was left out for its quota
- **WHEN** the maintainer says to merge it without that seat, the decision is recorded with the line for it, and the close stage runs with `--accept-report`
- **THEN** the reviewed commit is merged, and the result, the squash message and the closing summary say that no cross-model reviewer took part

##### Example: a decision that goes without the cross-model seat

| The round | The decision's line | Result |
| --- | --- | --- |
| clean, that seat missing, with the record | names the seat | merged, one rule set aside |
| the same, no decision | none | stopped: degraded |
| the same | does not name the seat | stopped |
| the same, the third round of an unattended run | names the seat | merged, two rules set aside |
| the same, and the quota was used up when the run started | names the seat | merged |
| the same, no record; or one of another report, another commit or another reason | names the seat | stopped |
| the record goes during the CI wait | names the seat | stopped |
| `declined by the user` in the place of the quota | names the seat | stopped |
| a Claude seat missing as well: `4 / 6`, or an item of its own, or named in the same item, or after the count in the reviewers line, or in a line below Engine | names the seat | stopped |
| a Rejected finding, a finding above the limit, severities not compared, a newer report, a comment of another person, or a failure of CI | names the seat | stopped, for that reason |
| any, while the unattended marker is set | none can be printed | stopped |
| any, in a cloud session | none can be printed | stopped |

##### Example: which report lacks only that seat

| `Round check:` | Reviewers | Below `### Process Gaps` | `only_quota_gap` |
| --- | --- | --- | --- |
| `cross-model not run (its quota is used up); …` | 5 / 6 | the one item | true |
| the same | 5 / 6 | the one item with `; it resets at 2026-12-26 09:00+0800` | true |
| the same | 5 / 6 | two items, more in the item, or anything after the list | false |
| the same | 5 / 6 | the one item, and `Process Gaps` once more elsewhere | false |
| the same | 4 / 6 or 6 / 6 | the one item | false |
| the same | 5 / 6, and more words in that line | the one item | false |
| the same | 5 / 6, and another count of reviewers | the one item | false |
| the same | 5 / 6, and a line `logic: Agent failed, coordinator fallback` anywhere | the one item | false |
| `cross-model not run (declined by the user); …` | 5 / 6 | the one item | false |
| `cross-model not completed (exit 1); …` | 5 / 6 | the one item | false |

#### Scenario: The stop names the decision

- **GIVEN** an unattended run whose clean report lacks only the cross-model seat, because its quota was used up
- **WHEN** the close stage refuses the round and nobody decided
- **THEN** the reason says that a person may decide to merge without that seat, and the run report asks for it under `Next:`

##### Example: which stop names the way to merge without the seat

| The round the close stage refuses | The reason names the way |
| --- | --- |
| clean, that seat missing for its quota | yes |
| the same, and the quota was used up when the run started | yes |
| the same, with a stop mode | yes |
| a Claude seat missing as well | no |
| that seat missing, and a Rejected finding | no |
| that seat missing, and a Blocking or In-scope fix finding of severity MEDIUM | no |
| that seat missing, and an incomplete coverage line, or severities that were not compared | no |
| that seat missing, and a LOW In-scope fix finding, without a stop mode | yes |
| the same, with a stop mode | no |
| that seat missing, direct-commit, or an issue of a rest run | no |
