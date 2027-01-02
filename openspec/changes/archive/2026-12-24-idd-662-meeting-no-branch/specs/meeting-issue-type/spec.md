## MODIFIED Requirements

### Requirement: Routing consumers honour the meeting type

For a diagnosed meeting issue — one whose latest trusted Diagnosis comment records `meeting` under `### Type` (see the actionability-gate capability) — the routing consumers `idd-all`, `idd-plan`, `idd-implement`, and `idd-list` SHALL pass that Diagnosis type to the actionability gate and SHALL route on it before any complexity tier. They SHALL NOT take the type from issue labels or the issue body, which the issue author can edit; every later step of `/idd-all` that needs the type (the branch unwind, verify, push, the final report) SHALL read it from the trusted Diagnosis again rather than from the issue body. `/idd-all` SHALL dispatch an actionable meeting issue to the meeting-adapted `/idd-plan` when its interaction mode is attended, and SHALL stop at the diagnosed state and record an action item stating that it stopped there and that the next step is an attended `/idd-plan` or `/idd-close` when its interaction mode is unattended; the report of such a run and its action item SHALL say that `/idd-all #N --no-pr` run again writes the Meeting Plan; a Meeting Plan is optional, because the meeting close gate falls back to the Diagnosis Phase C when no plan stage ran. In neither mode SHALL `/idd-all` invoke `/idd-implement` or `/idd-verify`, push a branch, or open a pull request for a meeting issue. In pull-request mode, when the latest trusted Diagnosis records `meeting` already before the branch setup, the branch setup SHALL NOT check that the working tree is clean, SHALL NOT require the default branch, and SHALL NOT make, change or check out a branch; it SHALL say so in one line, and SHALL record it where every later step can read it. A type that is not known then, or cannot be read, takes the branch setup as before. The branch that is checked out in a run without a branch is the user's, also when its name is that of a branch of this issue: no later step of that run, a batch that goes on to its next issue included, SHALL change to another branch, delete that branch, commit on it or push it, and the final report SHALL NOT count its commits as those of the run. When the type that the trusted Diagnosis records after the diagnosis step of such a run is not `meeting`, or cannot be read, the run SHALL stop before the implementation, whatever branch is checked out and also when the run went on as direct-commit, and SHALL say to run `/idd-all` again; whether a run has a branch SHALL NOT be guessed when it cannot be told. When the run made the branch before the type was known, `/idd-all` SHALL, after the diagnosis, return to the default branch, first committing the attachment manifest that diagnosis wrote onto that feature branch and keeping that branch unpushed, except in a Claude Code cloud session, where the branch is pushed without a pull request because the container disappears (deleting it only when it carries no commit and has no upstream), and SHALL name the kept branch and what to do with it in its output and final report; its final report SHALL NOT claim a verification, implementation commits or a pull request. When a later step of a run that `/idd-all` routed as code work reads a meeting Diagnosis — which can only have appeared after that routing — the run SHALL stop without verifying or pushing rather than switch to the meeting route (a step that cannot read the type continues on the route the run took, except that no push happens without a readable type), and the final report SHALL follow the route the run actually took and warn that the type changed. `/idd-implement` SHALL refuse an actionable meeting issue with a message that names the meeting type and points to `/idd-plan` or `/idd-close`, and SHALL NOT instruct the user to correct the Diagnosis; a meeting issue the gate withholds is handled by the parked or blocked rules. `/idd-list` SHALL suggest `/idd-plan` as the next action for an actionable meeting issue in the `diagnosed` phase and `/idd-close` for one in the `planning` phase, which `/idd-update` sets when it reads a Meeting Plan.

#### Scenario: attended orchestration plans a meeting issue

- **WHEN** `/idd-all` runs in attended mode on an actionable diagnosed meeting issue whose Diagnosis has no complexity tier
- **THEN** it dispatches to the meeting-adapted `/idd-plan`
- **AND** it does not invoke `/idd-implement` or `/idd-verify` and does not open a pull request

#### Scenario: unattended orchestration stops at diagnosed

- **WHEN** `/idd-all` runs in unattended mode on an actionable diagnosed meeting issue
- **THEN** it does not run `/idd-plan`, `/idd-implement`, or `/idd-verify`
- **AND** its final report lists an action item saying it stopped at diagnosed and naming an attended `/idd-plan` or `/idd-close` as the next step
- **AND** the report and the action item say that `/idd-all #N --no-pr` run again writes the Meeting Plan
- **AND** its final report claims no verification, no implementation commits and no pull request

#### Scenario: pull-request mode leaves a clean default branch and keeps the manifest

- **WHEN** `/idd-all` runs in pull-request mode on an issue that had no Diagnosis when the branch was made, the run diagnoses it as a meeting, and diagnosis wrote the attachment manifest
- **THEN** the manifest is committed on the feature branch, which is kept and not pushed
- **AND** the working tree is on the default branch and clean, so the next pull-request-mode run can start
- **AND** the output names the kept branch and how to push or delete it

#### Scenario: a diagnosed meeting needs no clean tree and no branch

- **GIVEN** the latest trusted Diagnosis of #7 records `meeting`, and the clone is on the branch `wip` with uncommitted changes
- **WHEN** `/idd-all #7` runs there in pull-request mode
- **THEN** the run does not stop at the working tree, makes no branch, and leaves the checked-out branch and the files as they are

##### Example: the branch setup by the type that is known at the start

| latest Diagnosis | the clone | the branch setup |
| --- | --- | --- |
| meeting, trusted | on `wip`, with changes | goes on; no branch, nothing changed |
| meeting, trusted | clean, on the default branch | goes on; no branch |
| meeting, trusted | on `idd/7-x`, with changes | goes on; stays there |
| bug, trusted | on `wip`, with changes | stops, as before |
| none | clean, on the default branch | makes `idd/7-…`, as before |
| meeting, but the comments cannot be read | with changes | stops, as before |
| meeting, by an account that cannot write | with changes | stops, as before |

#### Scenario: the type changes when a run without a branch diagnoses again

- **WHEN** a run made no branch because the Diagnosis said `meeting`, and the Diagnosis it writes records `bug`
- **THEN** the run stops before the implementation and says to run `/idd-all #7` again

##### Example: what a run without a branch does after the diagnosis

| checked out | ralph-loop | latest Diagnosis then | the run |
| --- | --- | --- | --- |
| `main` | installed | bug | stops |
| `wip`, with changes | installed | bug | stops; branch and files as they were |
| `idd/7-x`, with changes | installed | bug | stops; branch and files as they were |
| `idd/7-x`, with changes | missing, so direct-commit | bug | stops; branch and files as they were |
| `wip`, with changes | missing, so direct-commit | bug | stops; branch and files as they were |
| `idd/7-x`, with changes | installed | none | stops |
| `idd/7-x`, with changes | installed | the comments cannot be read | stops |
| `idd/7-x`, with changes | installed | meeting | takes the meeting route; branch and files as they were |
| `idd/7-x`, with changes | missing, so direct-commit | meeting | takes the meeting route; branch and files as they were |

#### Scenario: an edited issue body does not change the route

- **WHEN** an issue was diagnosed as `bug`, implemented by `/idd-all`, and the issue author then changes the body to declare `meeting`
- **THEN** `/idd-all` still runs verify and the push for it, because later steps read the type from the trusted Diagnosis, not from the body

#### Scenario: a meeting Diagnosis that appears mid-run stops a code run

- **WHEN** `/idd-all` routed an issue as code work and, before verify, the latest trusted Diagnosis comes to record `meeting` and the run can read it
- **THEN** the run stops before `/idd-verify` and before any push
- **AND** its message says that commits this run made stay where they are

#### Scenario: implement refuses a meeting issue without blaming the Diagnosis

- **WHEN** `/idd-implement` is invoked on an actionable diagnosed meeting issue
- **THEN** it stops before creating a branch or committing
- **AND** its message names the meeting type and points to `/idd-plan` or `/idd-close` rather than asking for the Diagnosis to be corrected

#### Scenario: list suggests the meeting next action

- **WHEN** `/idd-list` shows an actionable diagnosed meeting issue in the `diagnosed` phase
- **THEN** the suggested next action is `/idd-plan`
- **AND** when the issue is in the `planning` phase because a `## Meeting Plan` comment was recorded, the suggested next action is `/idd-close`

#### Scenario: an undiagnosed meeting issue still needs diagnosis

- **WHEN** `/idd-list` shows an issue whose body declares `meeting` but that has no trusted Diagnosis comment, no `parking-lot` label and an empty `### Blocking` section
- **THEN** it appears in the undiagnosed group with `/idd-diagnose` as the next action
