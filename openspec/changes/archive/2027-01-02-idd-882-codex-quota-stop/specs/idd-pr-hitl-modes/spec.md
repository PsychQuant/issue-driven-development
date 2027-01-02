## MODIFIED Requirements

### Requirement: PR path preserves v2.40.0 behavior

When the resolved path is `PR`, `idd-all` SHALL behave identically to v2.40.0 up to and including PR creation: enforce a feature branch off the default branch, pass an unattended hint to every sub-skill invocation when the interaction is `unattended` (on the PR path it is `attended` only in a Claude Code cloud session that a person attends), push the branch, and create a PR after verify PASS, or, in a run that stops before verify because the Codex quota is used up (requirement "A run can stop before verify when the Codex quota is used up"), after the local CI gate and without a verify. `idd-all` SHALL be the one that pushes and opens the pull request: it SHALL call `idd-implement`, directly or through `idd-plan`, with `--pr-by-caller`, and `idd-implement` SHALL then neither push nor open one, so that no pull request exists before verify, or that stop, and `pr-check` have run. After the PR is created, the run SHALL continue under the requirement "Clean verify leads to merge and close"; callers such as `/loop` automation therefore observe the issue closed, not left open at verified, unless the run carries `--review`, stops before verify, stops at a guardrail, or stops because its intent was not confirmed or someone else became involved (requirements "The close stage merges only runs whose intent was confirmed" and "The close stage stops when someone else became involved").

#### Scenario: PR path enforces feature branch

- **GIVEN** resolved path is `PR`
- **AND** the working tree is on the default branch with no uncommitted changes
- **WHEN** Phase 0.5 completes
- **THEN** `idd-all` checks out a new branch named `idd/<N>-<slug>` per `references/pr-flow.md`

#### Scenario: PR path passes unattended hint

- **GIVEN** resolved interaction is `unattended`
- **WHEN** `idd-all` invokes any sub-skill via the `Skill` tool
- **THEN** the args string includes an `UNATTENDED MODE` directive instructing the sub-skill to suppress `AskUserQuestion` calls and converge in one round

#### Scenario: PR path opens PR after verify PASS

- **GIVEN** Phase 4 verify reports zero blocking findings
- **AND** resolved path is `PR`
- **WHEN** Phase 5 executes
- **THEN** `idd-all` runs `git push -u origin <branch>` and opens the pull request over REST (`POST repos/<owner>/<repo>/pulls`) with a body containing `Refs #<N>` and forbidding any `Closes` / `Fixes` / `Resolves` trailer

##### Example: the pull request is opened by idd-all after verify

- **GIVEN** a feature branch with commits and the Step 5.5 block of `idd-implement`
- **WHEN** it runs with `PR_BY_CALLER` filled in as `yes`, which the skill does when its arguments hold `--pr-by-caller`
- **THEN** it ends with 0, nothing is pushed and GitHub is not called; and `idd-all` and `idd-plan` name `--pr-by-caller` where they call `idd-implement`

### Requirement: A run whose Codex quota is used up says so at the start and reaches the pull request

`idd-all` SHALL probe the cross-model seat once before it diagnoses or implements anything, outside a cloud session and outside a sub-run of a chain: `close-stage.py init --codex-call <codex-call>` runs the probe and writes into the run state whether the quota was used up. It SHALL tell the person when it was. A run whose run state says so SHALL NOT be merged by the close stage, and `next` SHALL answer no merge for it, also when a later verify round has the cross-model seat again; only a person's recorded decision (`--accept-report`) merges it, and where the round to be merged lacks the seat, only a decision that names the missing seat (requirement "A decision can merge a round without the cross-model seat"). An unattended run SHALL then go on, unless it is set to stop before verify (requirement "A run can stop before verify when the Codex quota is used up"): it passes `--accept-no-cross-model` to `idd-verify`, so that the round runs with the other reviewers, the report says which seat is missing, and the pull request is opened; the close stage does not merge such a run by itself. An attended run SHALL ask unless the person gave the flag. Any other answer of the probe changes nothing.

When `idd-verify` ends with `Verify stopped:`, nothing was verified: `idd-all` SHALL run neither the gate nor `next`, SHALL make no fix, and SHALL push nothing.

#### Scenario: A run overnight on an account without quota

- **GIVEN** an unattended run and a quota that is used up until the next morning
- **WHEN** the run starts
- **THEN** it says so first, the pull request is open at the end with a report that lacks the cross-model seat, and nothing was merged

##### Example: a run whose Codex quota is used up

| Interaction | The person gave `--accept-no-cross-model` | Passed to `idd-verify` |
| --- | --- | --- |
| unattended | no | yes |
| attended | no | no: the person is asked |
| attended | yes | yes |

##### Example: a run that started with the Codex quota used up

| Start-up probe | Later round | Close stage | `next` |
| --- | --- | --- | --- |
| quota used up | clean, with the cross-model seat | does not merge | merge false |
| available | clean | merges | merge true |

## ADDED Requirements

### Requirement: A run can stop before verify when the Codex quota is used up

The IDD config field `cross_model_quota` SHALL choose what an unattended `idd-all` run does when the probe at its start says that the quota of the cross-model seat is used up: `continue`, the same as no such field, or `stop-before-verify`. Any other value, and a config file that is not one JSON object, SHALL count as `stop-before-verify`, with a warning. `--accept-no-cross-model` SHALL win over the field for one run.

`close-stage.py init` SHALL take the decision once, from `--on-quota` and the probe, and SHALL write it into the run state as `stop_before_verify`: the reason, with the reset time when the answer gave one. Every later step SHALL read it there. `idd-all` SHALL stop with a line that names the lost value, before it records the run, when it has neither of the two values to give. These runs SHALL NOT get it (closed list): an attended run, a sub-run of a chain, a run whose probe was not made (a Claude Code cloud session), and one whose probe says available or cannot tell. A run with `--review` and an issue of a rest run get it as any other.

Before its first verify `idd-all` SHALL read `stop_before_verify` together with the `run_id` of the record. When its own `init` wrote a record and the one there now is another run's, or there is none, it SHALL stop as a replaced run does (scenario "A replaced run stops"): no verify, no push, no pull request, and nothing removed.

A run with `stop_before_verify` SHALL NOT call `idd-verify`, and its Phase 4 SHALL call neither the gate nor `next`; Phase 5 calls both with `--read-only yes`, which records nothing. It SHALL run the local CI gate and, when that lets it go on, push the branch and open the pull request. The text of the pull request SHALL say that its commits are not verified and why, and SHALL NOT tick the box of verify, whatever the gate reads. Without `--review` and without a stop mode it SHALL also say that a later rest run may verify them on this branch and merge it, in the words by which a rest run knows such a pull request (requirement "Open pull requests are handled before the issues" of `idd-all-rest`), and that `/idd-all #N` goes on at once after the reset. With either of them, or when one of them cannot be read, it SHALL say instead that the run will not merge it and a person decides, and that `/idd-all #N` with the same flags goes on. It SHALL NOT name `/idd-verify #N --pr P`: after the report of that command no run merges the pull request. The close stage SHALL stop with the same reason before it reads anything from GitHub, unless a person's recorded decision is given (`--accept-report`). The report SHALL have the reason and the reset time under `Stopped:`, with `--review` too, and under `Next:` the ways to go on, in this order: `/idd-all #N` with the same flags, which takes a Diagnosis that still holds as it is and does only what is left of the implementation; `/idd-all rest`, once a person removed the directory an earlier rest run left for the issue and while no working tree of the repository has its branch checked out; and, for a person who merges, `/idd-verify #N --pr P`, which makes no new diagnosis or implementation. With the last one it SHALL say that its report is a comment on the pull request, after which neither `/idd-all` nor a rest run merges it, and that a fix made after it is pushed before the pull request is verified again. In a rest run the reason recorded for the issue SHALL also name the pull request and `/idd-all #N`, with `--review` when the run has it. The line that Phase 6 prints when it keeps the record of such a run SHALL NOT say that the close stage can run again for the same commit.

#### Scenario: An overnight run waits for the complete verify

- **GIVEN** an unattended run in a repository whose config has `"cross_model_quota": "stop-before-verify"`, and a quota that is used up until the next morning
- **WHEN** the implementation is done
- **THEN** no reviewer is dispatched, the pull request is open and says that nothing was verified, nothing is merged, and the report names the time of the reset and the command that goes on

##### Example: what the field and the flag give

| `cross_model_quota` | `--accept-no-cross-model` | What a used-up quota does |
| --- | --- | --- |
| no config, or no such field | no | continue |
| `"continue"` | no | continue |
| `"stop-before-verify"` | no | stop-before-verify |
| `"stop-before-verify"` | yes | continue |
| `"stop"`, `null`, or a file that is not JSON | no | stop-before-verify, with a warning |

##### Example: which run stops before verify

| Run | Probe at the start | Phase 4 |
| --- | --- | --- |
| unattended, set to stop | quota used up | stops, with the reset time when there is one |
| the same with `--review` | quota used up | stops |
| unattended, set to continue, or `init` without `--on-quota` | quota used up | verify runs |
| attended, set to stop | quota used up | verify runs, after the question |
| a sub-run of a chain, set to stop | quota used up | verify runs |
| a cloud session, set to stop | not made | verify runs |
| unattended, set to stop | available, or cannot tell | verify runs |
| unattended, and the record is another run's by now, or gone | any | stops as a replaced run |

##### Example: what the pull request says

| Run state | Gate | Text |
| --- | --- | --- |
| `stop_before_verify` | no report | not verified, the reason with the reset time, a later rest run may verify and merge it, `/idd-all #7` goes on at once; the box is not ticked |
| the same, of a run with `--review` or with a stop mode | no report | not verified, the reason with the reset time, a person decides, `/idd-all #7` with the same flags goes on; the box is not ticked |
| `stop_before_verify` | a clean report turned up | the same as without a report |
| quota used up, set to continue | no report | what the gate says, as before |
| a new run after the reset | clean | what the gate says, as before |

##### Example: what the close stage does

| Run state | Newest report | `close-stage.py run` |
| --- | --- | --- |
| `stop_before_verify` | clean, with the cross-model seat | stops before it reads GitHub, with the reason and the reset time |
| the same, and a person's decision about a report made since | one MEDIUM finding | merges only with `--accept-report` |
| recorded again after the reset, by a new `/idd-all #N` | clean, with the cross-model seat | merges |

##### Example: the ways to go on

| Where | What it names, in this order |
| --- | --- |
| `Next:` of the report, and the field in `references/config-protocol.md` | `/idd-all #N`, `/idd-all rest`, `/idd-verify #N --pr P` |
| the reason of the issue in the total report of a rest run | the pull request and `/idd-all #N` |
