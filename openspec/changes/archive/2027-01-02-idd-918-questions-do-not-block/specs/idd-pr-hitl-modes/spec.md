## MODIFIED Requirements

### Requirement: Mode resolution from pr_policy and flags

`idd-all` SHALL resolve a `(path, interaction)` tuple at Phase 0.5 from the existing `pr_policy` config field, `--pr` / `--no-pr` per-invocation flags, and the new `--in-chain` per-invocation flag introduced in v2.55.0+. The two axes MUST derive from a single source of truth — either `pr_policy` or `--in-chain` — to prevent duplicate config surfaces.

Resolution precedence (first match wins):

1. `--in-chain` flag → `(direct-commit, unattended)` — chain context tuple introduced for `/idd-all-chain` recursive invocations
2. `--pr` flag → `(PR, unattended)`
3. `--no-pr` flag → `(direct-commit, unattended)`; in a Claude Code cloud session (capability `cloud-session-runtime`) the run stops before it makes anything and says what to do instead (#918)
4. Fork detected (`gh repo view --json isFork` returns true) → `(PR, unattended)` regardless of config
5. `pr_policy: always` → `(PR, unattended)`
6. `pr_policy: never` → `(direct-commit, unattended)`
7. `pr_policy: ask` (explicitly set) → a question of the run (capability `run-questions`): the answer is the path of the invocation, and without an answer the path is `PR`. In rest mode (capability `idd-all-rest`) the question is asked once, before the run starts, and is which path the whole run takes
8. `pr_policy` absent (no config file, or field missing) → `(PR, unattended)` — v2.40.0 backward-compat default; protects existing `/loop` automation callers from interactive hang

The interaction is `unattended` in every row (#918): it says that the run does not stop and wait, not that nobody is there. How a run asks, waits and goes on is the same on both paths (capability `run-questions`), and only the path depends on the flags and the configuration. `idd-all` SHALL write the unattended marker on both paths.

A Claude Code cloud session is looked at between steps 3 and 4: it resolves to `(PR, unattended)`, whether or not a person attends it and whatever the repository and `pr_policy` say, because a commit that was not pushed is lost with the container; where `pr_policy` is `never`, the notice says that it does not apply there. The run then stops at verified as with `--review`.

The resolved tuple MUST be printed as a one-line notice before any state-mutating action, e.g. `→ Path: direct-commit (unattended) — pr_policy=never` or `→ Path: direct-commit (unattended) — flag=--in-chain`.

In a Claude Code cloud session `--in-chain` MUST be refused, because its commits are not pushed.

The `--in-chain` flag MUST NOT be combined with `--pr` or `--no-pr` in the same invocation. Combining them MUST cause `idd-all` to abort with a conflict error before Phase 0.3 universal pre-flight gates run.

When tuple is `(direct-commit, unattended)` resolved from `--in-chain`, `idd-all` Phase 0.5 MUST skip PR-mode branch creation (no `git checkout -b idd/<N>-<slug>`) and remain on the current branch (assumed to be a cluster branch managed by the calling `/idd-all-chain` shell). Phase 5.5 PR creation MUST be skipped entirely (the cluster PR is opened by `/idd-all-chain` Phase 3 after the chain queue completes).

#### Scenario: explicit --no-pr flag

- **WHEN** user invokes `idd-all #42 --no-pr`
- **THEN** `idd-all` resolves `(path, interaction) = (direct-commit, unattended)`
- **AND** prints `→ Path: direct-commit (unattended) — flag=--no-pr` before Phase 1

#### Scenario: pr_policy=never config

- **GIVEN** `.claude/issue-driven-dev.local.json` contains `"pr_policy": "never"`
- **WHEN** user invokes `idd-all #42` with no `--pr` / `--no-pr` flag
- **THEN** `idd-all` resolves `(path, interaction) = (direct-commit, unattended)`

#### Scenario: fork forces PR path

- **GIVEN** the target repo is a fork (`gh repo view --json isFork` returns true)
- **AND** config sets `pr_policy: never`
- **WHEN** user invokes `idd-all #42`
- **THEN** `idd-all` resolves `(path, interaction) = (PR, unattended)` and prints a one-line override notice citing fork detection

#### Scenario: backward-compatible default (explicit --pr)

- **GIVEN** no `pr_policy` config exists and the repo is not a fork
- **WHEN** user invokes `idd-all #42 --pr`
- **THEN** `idd-all` resolves `(path, interaction) = (PR, unattended)` — identical to v2.40.0 behavior

#### Scenario: backward-compatible default (no flag, no config)

- **GIVEN** no `pr_policy` config exists and the repo is not a fork
- **AND** user invokes `idd-all #42` with no `--pr` / `--no-pr` flag (the typical `/loop` automation shape)
- **WHEN** Phase 0.5 mode resolution runs
- **THEN** `idd-all` resolves `(path, interaction) = (PR, unattended)` and prints `→ Path: PR (unattended) — pr_policy absent (v2.40.0 default)` before Phase 1
- **AND** does NOT invoke `AskUserQuestion`; absent-config callers never hang waiting for interactive input

#### Scenario: explicit ask asks and does not block

- **GIVEN** `.claude/issue-driven-dev.local.json` contains `"pr_policy": "ask"` (explicitly set, not omitted)
- **AND** user invokes `idd-all #42` with no `--pr` / `--no-pr` flag
- **AND** the repo is not a fork
- **WHEN** Phase 0.5 mode resolution runs
- **THEN** `idd-all` prints a question with two options (PR and direct-commit) and waits for it as capability `run-questions` says
- **AND** the answer is the path of the invocation; without an answer it is `PR`

#### Scenario: in-chain flag resolves to chain-context tuple

- **GIVEN** user has a cluster branch `idd/chain-28-foo` checked out (e.g. from `/idd-all-chain` Phase 0)
- **WHEN** the chain shell invokes `idd-all #34 --in-chain`
- **THEN** `idd-all` resolves `(path, interaction) = (direct-commit, unattended)`
- **AND** prints `→ Path: direct-commit (unattended) — flag=--in-chain` before Phase 1
- **AND** Phase 0.5 PR-mode branch creation is skipped; the invocation remains on `idd/chain-28-foo`
- **AND** sub-skills receive an `UNATTENDED MODE` directive suppressing `AskUserQuestion`
- **AND** Phase 5.5 PR creation is skipped (the cluster PR is opened later by `/idd-all-chain`)

#### Scenario: in-chain flag conflicts with --pr or --no-pr

- **GIVEN** any combination such as `idd-all #34 --in-chain --pr` or `idd-all #34 --in-chain --no-pr`
- **WHEN** Phase 0.2 argument parsing runs
- **THEN** `idd-all` aborts with a conflict error message naming both flags and instructing the user to pick exactly one
- **AND** does NOT proceed to Phase 0.3 universal pre-flight gates

##### Example: the skill asks once in rest mode for the whole run

- **GIVEN** `skills/idd-all/SKILL.md`
- **WHEN** the preflight step of its rest section and its Step 0.5 are read
- **THEN** the preflight step says that `pr_policy: ask` is asked once there, that the question is whether the whole run takes the PR path or direct-commit; and Step 0.5 says that in rest mode the path is not resolved again for each issue

##### Example: how a cloud session resolves the mode

| `CLAUDE_CODE_REMOTE` | attended signal | flag | `pr_policy` | result |
| --- | --- | --- | --- | --- |
| `true` | `1` | none | `never` | `(PR, unattended)`, and the notice says that `pr_policy=never` does not apply |
| `true` | unset | none | `never` | `(PR, unattended)` |
| `true` | `1` | none | `always` | `(PR, unattended)` |
| `true` | `1` | `--no-pr` | `always` | stops |
| `true` | `1` | `--pr` | `never` | `(PR, unattended)` |
| `true` | `1` | `--in-chain` | `never` | stops |
| unset | unset | `--no-pr` | `always` | `(direct-commit, unattended)` |
| unset | unset | `--in-chain` | `always` | `(direct-commit, unattended)` |

- **GIVEN** the environment, flag and config of the row
- **WHEN** the resolution block of Step 0.5 runs
- **THEN** it ends with the result of the row

### Requirement: PR path preserves v2.40.0 behavior

When the resolved path is `PR`, `idd-all` SHALL behave identically to v2.40.0 up to and including PR creation: enforce a feature branch off the default branch, pass an unattended hint to every sub-skill invocation, push the branch, and create a PR after verify PASS. `idd-all` SHALL be the one that pushes and opens the pull request: it SHALL call `idd-implement`, directly or through `idd-plan`, with `--pr-by-caller`, and `idd-implement` SHALL then neither push nor open one, so that no pull request exists before verify and `pr-check` have run. After the PR is created, the run SHALL continue under the requirement "Clean verify leads to merge and close"; callers such as `/loop` automation therefore observe the issue closed, not left open at verified, unless the run carries `--review`, stops at a guardrail, or stops because its intent was not confirmed or someone else became involved (requirements "The close stage merges only runs whose intent was confirmed" and "The close stage stops when someone else became involved").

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

### Requirement: Documentation reflects two-mode contract

The `idd-all` SKILL.md frontmatter `argument-hint` and `description` SHALL document the new mode matrix. `references/pr-flow.md` SHALL include an additive section stating that `idd-all` consumes `pr_policy` identically to `idd-implement`. The skill body SHALL include at least one usage trace per path — a `(PR, unattended)` example and a `(direct-commit, unattended)` example.

#### Scenario: argument-hint mentions --no-pr

- **WHEN** a user reads the `idd-all` SKILL.md frontmatter
- **THEN** the `argument-hint` field includes `--no-pr` and a one-line description of the direct-commit path it triggers

#### Scenario: pr-flow.md cross-references idd-all

- **WHEN** a maintainer reads `references/pr-flow.md`
- **THEN** the document contains a section titled `idd-all path resolution` (or equivalent) explicitly stating that `idd-all` resolves `pr_policy` per the same algorithm as `idd-implement`

### Requirement: Clean verify leads to merge and close

After verify, `idd-all` SHALL ask the verify gate whether the latest verify round is clean. When the gate reports `clean` (for a run with a stop mode: when requirement "A configured stop mode decides when the fix loop stops and whether the run merges" allows the merge), the path is `PR`, and every merge guardrail passes, `idd-all` SHALL squash-merge the PR, fetch the remote default branch, and invoke `/idd-close #<N>` with the orchestrated directive, without asking the user first. When the path is `direct-commit`, the push-then-close behaviour of the requirement "Direct-commit path stays on current branch and skips PR" applies. `idd-all` SHALL NOT merge or close when the run carries `--review`, when it runs with `--in-chain`, or when the issue type is `meeting`. Every check that guards the merge or the push SHALL run in the same process as the merge or the push, and the run's flags SHALL be read from a run-state record written when the mode is resolved, not from shell state or the model's memory. Every value in that record SHALL be given explicitly when it is written (a lost value is an error, never a default that allows merging); a missing or foreign record, or one more than 24 hours old, SHALL stop the close stage. The age is measured from the last verify round the record holds, or from the record's creation when it holds none, so that a long run is not stopped by its own length. A run without a stop mode, which has two rounds at most, SHALL also stop when its record was created more than 7 days ago. The age SHALL be checked when the close stage starts and again right before the merge or the push. What happened after the run began is read from the record's creation, whatever its age. The close stage SHALL also stop when the path of the run is not the one that was asked for, when the issue's author or the last editor of its body lacks write access to the repository, when the fetch or push URL of the clone's `origin` is not `github.com/<repo>`, and when a workflow publishes on a push to the default branch. Publishing detection is a named limit (maintainer decision after verify round 7): it reads the workflow files for a list of known publishing steps and treats a trigger it cannot read as publishing, so a release path that is not on the list (a `make` target, `rsync`, a remote action, a script at the repository root) is not detected and the merge publishes. A repository whose merges publish in such a way SHALL be run with `--review`.

#### Scenario: Clean verify on the PR path

- **GIVEN** resolved path is `PR`
- **AND** the verify gate reports `clean` and all merge guardrails pass
- **WHEN** the close stage runs
- **THEN** `idd-all` runs `gh pr merge <P> --squash` with a subject and body it composed, runs `git fetch`, invokes `/idd-close #<N>` with the orchestrated directive, and the run report starts with `Done:`

#### Scenario: Only follow-up findings remain

- **GIVEN** the latest verify round says PASS and has 0 Blocking, 0 In-scope fix, and 2 Follow-up findings
- **WHEN** the verify gate runs
- **THEN** it reports `clean`, the two follow-up issues are filed as before, and the run proceeds to merge and close

#### Scenario: Review flag keeps the run at verified

- **GIVEN** the run carries `--review`
- **AND** the verify gate reports `clean`
- **WHEN** Phase 6 runs
- **THEN** `idd-all` neither merges nor closes, and the report uses the "awaiting human acceptance" wording

#### Scenario: Chain context never merges or closes

- **GIVEN** the run carries `--in-chain`
- **WHEN** verify completes clean
- **THEN** `idd-all` neither merges nor closes, leaving the cluster PR to `/idd-all-chain`

#### Scenario: A run without a stop mode that waited for a person

- **GIVEN** a run without a stop mode whose second verify round was recorded 30 hours after the run began
- **WHEN** the close stage runs 2 hours after that round
- **THEN** it does not stop for age

##### Example: the age of a run

| Stop mode | Created | Last verify round | Result |
| --- | --- | --- | --- |
| none | 30 hours ago | 2 hours ago | not stopped for age |
| none | 30 hours ago | 26 hours ago | stopped: older than 24 hours |
| none | 30 hours ago | none recorded | stopped: older than 24 hours |
| none | 170 hours ago | 2 hours ago | stopped: older than 7 days |
| none | 2 hours ago | reaches 24 hours during the CI wait | stopped: older than 24 hours |
| `exhaustive-all` | 30 hours ago | 2 hours ago | not stopped for age |
| `exhaustive-all` | 30 hours ago | 26 hours ago | stopped: older than 24 hours |

#### Scenario: A stop-mode run is not stopped by its own length

- **GIVEN** a run with stop mode `exhaustive-all` whose run-state record was created 30 hours ago
- **AND** the record's last verify round was written 2 hours ago and the gate reports `clean`
- **WHEN** the close stage reads the record
- **THEN** the record's age is 2 hours and the close stage does not stop for age

### Requirement: The close stage merges only runs whose intent was confirmed

The close stage SHALL merge, push or close only when the run's intent was confirmed. It SHALL read the issue and its comments as GitHub renders them (`body_html`), and SHALL stop at verified, with the PR left open, when any of these holds (a closed list): a comment on the issue was posted by an account without write access to the repository, bots excepted; the issue body shows an open clarity question, read wherever GitHub shows it and whatever heading stands above it (in a table with a `Status` header, a row whose Status cell starts with `surfaced` or `deferred`; in a table without one, a row with a cell that is exactly `surfaced` or `deferred`; outside any table, a line with pipes whose cell starts with one of the two words; and under a Clarity Surface heading, as the diagnosis gate reads it, a row whose Status is none of `surfaced`, `deferred`, `resolved`, `dismissed` and `passed`, an empty cell included, and every row of the first table there when it has no `Status` column); the Diagnosis that idd-all Phase 2 routes on (the newest trusted comment with a `## Diagnosis` line) has no readable Complexity tier; any comment shows a record line `- **Reason**: <literal>` whose literal is `unattended-auto-Step-3.4-layerV-deferred` or `unattended-auto-Step-4-choice-default` and no Decision comment was posted after it; or the question list of the run holds the merge (requirement "An unreadable question list prevents the merge" of capability `run-questions`: a question about what the issue means has no answer, an answer is not in the work yet, or the list cannot be read). A plan that nobody approved is a question of the run and SHALL NOT stop the close stage (decision on #918). A Decision comment records what a person decided; it answers every record posted before it. The tier of the Diagnosis SHALL NOT stop the close stage: an unattended run that implemented a Plan, Spectra or SDD-warranted issue merges and closes like any other when every check passes (decision of 2026-11-10, comment 6761899504, which replaces that item of decision 6566557673). Proposed Corrections that an unattended run listed and nobody answered SHALL NOT stop the close stage either; the close stage SHALL count the comments that show a Proposed Corrections section with content after the latest Decision comment, put that count in its result as `proposed_corrections`, and the run report SHALL say how many there are and that they were not applied (decision of 2026-11-10, comment 6761657951). Foresay's traceable branch requires the intent to be clear and the action reversible; unattended runs skip intent confirmations on purpose and record that they did, and comments and attachments steer diagnose and implement. The Stage 1 strategy confirmation an unattended diagnose performs itself is attention, not a skipped confirmation, and is not on the list (decision of 2026-11-02, comment 6568180861). The threat model is an orchestrator that can be wrong, not one that deceives: these checks stop honest mistakes, and they cannot stop an orchestrator that deliberately mislabels a finding, omits a record or posts a Decision on its own.

#### Scenario: A comment by someone without write access

- **GIVEN** the verify gate reports `clean`
- **AND** one comment on the issue was posted by an account with read access only
- **WHEN** the close stage runs
- **THEN** `idd-all` neither merges nor closes, and the run report names the comment's author under `Stopped:`

#### Scenario: The tier does not decide the merge

- **GIVEN** the latest Diagnosis records a tier and every other check passes
- **WHEN** the close stage runs
- **THEN** the result is the one in the table below

##### Example: result by tier

| Tier in the latest Diagnosis | Interaction | Result |
| --- | --- | --- |
| `Simple` | unattended | merged |
| `Plan` | unattended | merged |
| `Spectra` | unattended | merged |
| `SDD-warranted` | unattended | merged |
| no readable tier | unattended | stopped |

#### Scenario: Proposed Corrections nobody answered

- **GIVEN** an unattended run whose Diagnosis lists a Proposed Corrections table with one row, and no later Decision comment
- **WHEN** the close stage runs with every other check passing
- **THEN** `idd-all` merges and closes, the result carries `proposed_corrections` of 1, and the run report says one comment lists corrections that were not applied

##### Example: the count in the result

| Comments with Proposed Corrections | Decision comment after them | `proposed_corrections` | Result |
| --- | --- | --- | --- |
| none | — | 0 | merged |
| the Diagnosis | none | 1 | merged |
| the Diagnosis and a verify report | none | 2 | merged |
| the Diagnosis | one, posted later | 0 | merged |

#### Scenario: A record posted as its own comment

- **GIVEN** an unattended diagnose posted the Diagnosis, then took a choice-first default and posted its record as a separate comment
- **WHEN** the close stage runs
- **THEN** `idd-all` neither merges nor closes, because the record has no later Decision comment

#### Scenario: A Decision answers a record

- **GIVEN** a Layer V deferral record on the issue, and a later Decision comment recording the maintainer's ruling
- **WHEN** the close stage runs with every other check passing
- **THEN** the record does not stop the run

#### Scenario: A resolved Clarity row keeps its reason

- **GIVEN** a Clarity Surface row reads `| ambiguity | x | y? | resolved | unattended-auto-Step-4.6-deferred |`
- **WHEN** the close stage runs
- **THEN** the row does not stop the run, because its status is no longer `deferred`

#### Scenario: A status outside the list

- **GIVEN** a row under `### Clarity Surface` whose Status is `open`
- **WHEN** the close stage runs
- **THEN** it stops, as the diagnosis gate does for the same row

##### Example: status values under the Clarity Surface heading

| Heading | Status cell | Result |
| --- | --- | --- |
| `### Clarity Surface` | `open` | stopped |
| `### Clarity Surface` | empty | stopped |
| `### Clarity Surface` | `Resolved` | stopped |
| `### Clarity Surface` | `resolved @ 2026-12-01 (reason: x)` | not stopped |
| `### Clarity Surface` | `dismissed`, `passed` | not stopped |
| `### Clarity Surface`, no Status column | — | stopped |
| `## Current Status` | `in progress` | not stopped |

#### Scenario: An open clarity question wherever GitHub shows it

- **GIVEN** the issue body holds a clarity row
- **WHEN** the close stage reads the body as GitHub renders it
- **THEN** the row stops the run or not as in the table below

##### Example: where the row stands and what its status says

| Where the row stands | Status cell | Result |
| --- | --- | --- |
| under `### Clarity Surface` | `surfaced` | stopped |
| under `#### Clarity Surface` | `surfaced` | stopped |
| inside a `<details>` block | `deferred` | stopped |
| inside a quote | `surfaced` | stopped |
| under a heading with another name | `surfaced` | stopped |
| a line with pipes GitHub did not draw as a table | `surfaced` | stopped |
| under `### Clarity Surface` | `deferred (see retry hint)` | stopped |
| under `### Clarity Surface` | `resolved @ … (reason: deferred to the next issue)` | not stopped |
| under `### Clarity Surface`, another cell quotes the word deferred | `resolved` | not stopped |
| inside a code fence | `surfaced` | not stopped |

### Requirement: Unattended fix loop covers in-scope findings with a two-round limit

This requirement applies to a run without a stop mode; a run with one follows requirement "A configured stop mode decides when the fix loop stops and whether the run merges". When the verify gate reports `not_clean`, `idd-all` SHALL, on both paths, fix every Blocking finding, and every In-scope fix finding unless the run carries `--review` or `--in-chain` (those runs never merge and keep the Blocking-only scope), in the same branch and run verify again, for at most 2 verify rounds in total (one fix pass between them). The number of rounds already run SHALL be read from the run-state record, not from the model's memory; every new commit the verify gate judged, and every new report on the same commit, counts as one round, also when its report was missing or could not be read or the fix pass made no commit. The close stage SHALL stop, without merging, an unattended run without a stop mode whose record holds more than 2 rounds, or whose newest verify report is not in the record, an empty record included, or whose record holds fewer attempts than rounds. When the run-state record cannot be read, or `next` answers undecided (its printed answer carries `decided: false`) with nothing recorded yet (round 0), a run without a stop mode SHALL count its rounds itself, as before the record existed, and from that round on SHALL keep counting itself for the rest of the run, not taking `next`'s count again (next counts only the rounds it recorded); the run stops at its own limit. Such a run has a round that is not in the record, so the close stage does not merge it. An undecided answer at a later round (next could not record a fix answer) is a stop that Phase 4 takes as it is. If the gate still reports `not_clean` after the second verify round, `idd-all` SHALL stop at verified without merging or closing. Before the fix pass `idd-all` SHALL print what it is about to fix as a question of the run (capability `run-questions`) and SHALL go on without waiting for an answer; an answer that leaves a finding to the person ends the loop at verified. A security vulnerability is still handed back to the person. When the gate reports `clean` with `low_in_scope` above zero, `idd-all` SHALL NOT change the branch for those findings (the commit that merges is the commit the round reviewed); it SHALL file them together as one follow-up issue before the close stage.

#### Scenario: Second round comes back clean

- **GIVEN** resolved interaction is `unattended`
- **AND** verify round 1 reports 0 Blocking and 2 In-scope fix findings
- **WHEN** `idd-all` fixes both findings and runs verify round 2, which reports 0 Blocking and 0 In-scope fix
- **THEN** the gate reports `clean` and the run proceeds to merge and close

#### Scenario: Second round still has an in-scope finding

- **GIVEN** resolved interaction is `unattended`
- **AND** verify round 2 reports 0 Blocking and 1 In-scope fix finding
- **WHEN** the fix loop checks its round count
- **THEN** `idd-all` stops at verified, does not merge, and the run report lists the remaining finding under `Stopped:`

#### Scenario: A clean round with LOW in-scope findings

- **GIVEN** verify round 1 says PASS with 0 Blocking and 2 In-scope fix findings, both LOW
- **WHEN** Phase 4 reads the gate
- **THEN** the gate reports `clean` with `low_in_scope` 2, `idd-all` makes no fix commit, files one follow-up issue listing both findings, and proceeds to the close stage with the reviewed commit

#### Scenario: A direct-commit run with findings

- **GIVEN** the path is `direct-commit`
- **AND** verify round 1 reports 1 Blocking finding
- **WHEN** Phase 4 evaluates the result
- **THEN** `idd-all` prints the finding as a question, fixes it without waiting, and runs verify round 2, as on the PR path

#### Scenario: A third round is caught by the close stage

- **GIVEN** an unattended run without a stop mode whose round record holds 3 verify rounds
- **AND** the third round's gate result is `clean`
- **WHEN** the close stage runs
- **THEN** it stops without merging, and the reason names the two-round limit

#### Scenario: An empty round record does not merge

- **GIVEN** a run without a stop mode whose round record is empty
- **AND** the newest verify report on the issue is clean
- **WHEN** the close stage runs
- **THEN** it stops without merging, and the reason says that Phase 4 never judged the report

#### Scenario: An undecided next keeps the fix round of a run without a stop mode

- **GIVEN** a run without a stop mode whose first gate could not write the round record
- **WHEN** `next` answers stop with `decided: false`
- **THEN** Phase 4 counts this as round 1 of 2 and fixes, and the close stage does not merge the run

##### Example: next says whether it decided

| Run state | `decision` | `decided` |
| --- | --- | --- |
| no gate result recorded yet (no stop mode) | stop | false |
| one not_clean round recorded (no stop mode, unattended) | fix | true |

#### Scenario: After an undecided round Phase 4 keeps its own count

- **GIVEN** a run without a stop mode, unattended, whose first gate could not write the round record
- **WHEN** later rounds are recorded, or the write keeps failing
- **THEN** the loop ends at round 2 by Phase 4's own count, and the close stage does not merge the run

##### Example: rounds after an undecided next

| next's answers | Phase 4 |
| --- | --- |
| undecided every round | fix at 1, stop at 2 |
| undecided, then fix (round 1 of 2) | fix at 1, stop at 2 |
| undecided, then stop (round 1) | fix at 1, stop at 2 |
| fix (round 1), then stop (round 2), all recorded | next's answers as they are |
| undecided at round 1 (next could not record a fix answer) | stop at 1, no own count |

### Requirement: idd-close honors the orchestrated directive from idd-all

When `/idd-close` is invoked with the `ORCHESTRATED BY /idd-all` directive, it SHALL apply these defaults instead of asking the user: when Step 1.55 reports commits not on the default branch, or Step 1.6 reports any warning (a checked item without a matching commit or artifact, a checked item whose file the issue added and then deleted, or a final-state check that could not run), it SHALL stop without closing and report why; follow-up mentions found by Step 3.5 SHALL be filed as issues per the IC_R011 default; a non-empty Residue read by Step 3.6 SHALL be recorded as residue without filing an issue; a document that the Step 6.3 doc-sync sweep finds stale SHALL NOT be committed and SHALL instead be listed in the closing summary under `### Doc-sync 檢查`; the Step 6.5 distribution sync SHALL be a question of the run (capability `run-questions`) that needs the person's consent: without it the sync SHALL be skipped and the command to run listed in the report. Without the directive, `/idd-close` SHALL behave exactly as before.

#### Scenario: Semantic check warns during an orchestrated close

- **GIVEN** `/idd-close` runs with the orchestrated directive
- **AND** Step 1.6 finds a checked Strategy item with no matching commit
- **WHEN** the close would proceed
- **THEN** `/idd-close` does not close the issue, and `idd-all` reports that the PR was merged but the issue was left open, with the Step 1.6 warning and the command `/idd-close #<N>`

#### Scenario: Semantic check finds a file the issue deleted again during an orchestrated close

- **GIVEN** `/idd-close` runs with the orchestrated directive
- **AND** Step 1.6 finds a checked item naming a file that a commit of the issue added and a later commit of the issue deleted
- **WHEN** the close would proceed
- **THEN** `/idd-close` does not close the issue, and `idd-all` reports that the PR was merged but the issue was left open, with the Step 1.6 warning and the command `/idd-close #<N>`

#### Scenario: A distribution sync nobody agreed to is skipped

- **GIVEN** `/idd-close` runs with the orchestrated directive
- **AND** Step 6.5 detects a plugin distribution
- **WHEN** Step 6.5 asked and nobody answered
- **THEN** no distribution command is executed, and the run report lists the command that would have run

#### Scenario: Manual close is unchanged

- **WHEN** a user runs `/idd-close #<N>` without the orchestrated directive
- **THEN** every existing question in `/idd-close` is asked exactly as before

##### Example: the Step 1.6 row of the orchestrated close table

- **GIVEN** the table of stops under `## Orchestrated close` in `skills/idd-close/SKILL.md`
- **WHEN** the `close-semantic-final-state` suite reads the row for Step 1.6
- **THEN** the row names a checked item whose artifact the issue deleted and a final-state check that could not run, and its default is to stop without closing

### Requirement: idd-all states which outward actions it runs without asking

`skills/idd-all/SKILL.md` SHALL carry a section headed `## 權限` that lists, as two closed tables, the outward actions `idd-all` itself starts: the actions it runs and then reports with an `Undo:` line, and the actions it asks a person about first. The basis SHALL be Foresay's `reversible` property: the state can be restored, no cost is unrecoverable, and nothing has been observed by another party. An outward action of `idd-all` that is on neither table SHALL be asked about first; no action SHALL be added to the first table because it resembles one that is there. An action a sub-skill starts follows that sub-skill. Where the rules of the person running `idd-all` are stricter than the section, those rules apply.

`idd-all` SHALL open the pull request of its run, and SHALL refresh the body of a pull request the same run opened earlier, without asking only when `close-stage.py pr-check` prints `"status": "open"`. The check reads the title and the body the run is about to send and the default branch as the local clone has it, and SHALL answer `ask` with a reason when any of these holds: the title is empty; the title or the body mentions an account (an `@` followed by a letter or digit and not preceded by a letter or digit, or an `@` written as a character reference; this is wider than what GitHub notifies on, and the extra cases only ask); the title or the body has a close keyword next to an issue reference; a `CODEOWNERS` file exists on the default branch at `.github/CODEOWNERS`, `CODEOWNERS` or `docs/CODEOWNERS` (opening the pull request would request a review from a person); or the default branch cannot be fetched or read. The check fetches the default branch before it looks for `CODEOWNERS`, so a file added during the run counts. The pull request is opened in the repository the run pushed its branch to, from the run's branch to the default branch, with no reviewer and no assignee. The privacy self-review of the title and the body stays with the model and is not part of this check. When the check answers `ask`, the run SHALL ask the person as capability `run-questions` says, with the digest of exactly this title and body as the subject of the question, and SHALL go on only with their consent to it. Without it the run SHALL NOT open the pull request and SHALL NOT change one that is already open: the branch stays pushed and the run report names the reason. An issue of a rest run is not asked about: it ends the same way. A push of the run's branch that fails SHALL stop the phase before any pull request is opened.

#### Scenario: A repository with a CODEOWNERS file

- **GIVEN** an unattended PR-mode run whose verify is clean
- **AND** the default branch has `.github/CODEOWNERS`
- **WHEN** the run reaches the step that opens the pull request
- **THEN** `pr-check` prints `"status": "ask"` naming the file, no pull request is opened, the branch stays pushed, and the run report names the reason

##### Example: pr-check by title, body and default branch

| Title and body | Default branch | `status` | Exit |
| --- | --- | --- | --- |
| `Refs #7`, no mention | no `CODEOWNERS` at any of the three paths | `open` | 0 |
| `Refs #7`, no mention | `.github/CODEOWNERS` exists | `ask` | 3 |
| `Refs #7`, no mention | `docs/CODEOWNERS` exists | `ask` | 3 |
| body has `thanks @someone` | no `CODEOWNERS` | `ask` | 3 |
| body has `mail t@example.test` and `` `pkg@1.2` `` | no `CODEOWNERS` | `open` | 0 |
| title has `fix #7` | no `CODEOWNERS` | `ask` | 3 |
| `Refs #7`, no mention | the default branch cannot be fetched | `ask` | 3 |
| `Refs #7`, no mention | `.github/CODEOWNERS` was pushed to the remote after the clone last fetched | `ask` | 3 |
| body has `_@someone_`, `-@someone`, `.@someone` or `(@someone)` | no `CODEOWNERS` | `ask` | 3 |
| body has `&#64;someone`, `&#x40;someone` or `&commat;someone` | no `CODEOWNERS` | `ask` | 3 |
| an empty title | no `CODEOWNERS` | `ask` | 3 |
| a title file that does not exist | any | usage error | 64 |

##### Example: which actions idd-all runs and reports, and which it asks about

| Action started by `idd-all` | Table | Undo, or why it cannot be undone |
| --- | --- | --- |
| create an issue, comment, edit its own issue body, set a label, push the baseline tag | runs and reports | edit or delete the record |
| push the run's branch (not the default branch, no `--force`) | runs and reports | delete the remote branch |
| open the run's pull request, or refresh the body of the one it opened, when `pr-check` prints `open` | runs and reports | `gh pr close <N>`; GitHub keeps the earlier body in the edit history |
| squash-merge, push on the default branch, `/idd-close`, when `close-stage.py run` passes every guardrail | runs and reports | `git revert`, `gh issue reopen` |
| delete the run's branch, remote and local, after the close stage merged its pull request, when `close-stage.py delete-branch` finds the pull request merged and the tip of each branch it deletes equal to the pull request's head commit, and, for the remote branch, no other open pull request that uses it | runs and reports | `git fetch origin refs/pull/<P>/head:refs/heads/<branch>`, then `git push origin <head commit>:refs/heads/<branch>` |
| open or change a pull request for which `pr-check` prints `ask` | asks first | a notification cannot be recalled |
| open a pull request in a repository other than the one `origin` names | asks first; `idd-all` has no step that does it | the other party has already seen it |
| any egress whose text did not pass the privacy self-review | asks first | published text cannot be recalled |
| delete any other branch (its pull request is open or was closed without a merge, its tip is not the pull request's head commit, another open pull request uses it, or it is not the run's branch), or push with `--force` (one use of `--force-with-lease` is not on this row: its value is the verified head commit and the action is the deletion of the run's merged branch, which the lease makes stricter) | asks first | the commits on it can be nowhere else, and a pull request that GitHub closed or moved to another base stays that way |
| publish: `gh release`, a marketplace sync, a tag other than the baseline tag | asks first | it has reached users |
| merge and close in a run that carries `--review` | a person does it | the flag means a person looks first |

### Requirement: A configured stop mode decides when the fix loop stops and whether the run merges

A run has a stop mode when the `--stop <mode>` flag of `idd-all`, or else the `verify_stop.mode` field of the resolved IDD config, names one of `early`, `exhaustive-blocking` or `exhaustive-all`. The flag takes precedence over the config. A flag with any other value SHALL stop `idd-all` before Phase 1 with a message naming the three values; so SHALL a `--stop` given more than once, and a bare `--stop` followed by another flag, which is never taken as its value. A config value outside the three SHALL be treated as no stop mode, and `idd-all` SHALL print one line saying so. The resolved mode, or its absence, SHALL be written into the run-state record when the mode is resolved and SHALL be read from there afterwards.

Each time `close-stage.py gate` reads a verify report that has not been read in this run, it SHALL append one round to the round record of the run-state record: the round number, the reviewed commit, the counts `blocking`, `in_scope` and `low_in_scope`, and whether the report's coverage line and reviewers line are complete; the latest gate result SHALL carry the two as well. Reading the same report again SHALL NOT add a round. The to-fix count of a round is `blocking + in_scope - low_in_scope`; for a run that carries `--in-chain`, and for a run that carries `--review` and has no stop mode, it is `blocking`.

After each round of a run with a stop mode, `idd-all` SHALL ask `close-stage.py next` whether to fix and verify again, and SHALL follow its answer; the model SHALL NOT decide this itself. `next` SHALL answer from the run-state record only (the mode, the round record and the latest gate result among it, and the other parts of it the rules below name, such as earlier `fix` answers and `--review` or `--in-chain`):

| Mode | Stops when | Merges on that stop |
|---|---|---|
| `early` | the to-fix count is 0, or, from round 2 on, it is not lower than the previous round's | when `blocking` is 0 |
| `exhaustive-blocking` | `blocking` is 0, or `blocking` was not lower than the previous round's in each of the last two rounds | when `blocking` is 0 |
| `exhaustive-all` | `blocking` is 0 and `in_scope` is 0, LOW findings included; for a run that carries `--in-chain`, `blocking` is 0 | always |

`--review` and the stop mode are two settings. A run that carries `--review` and has a stop mode, from the flag or from the config, SHALL stop where the table says and SHALL fix the same findings as a run without `--review`: Blocking and In-scope fix. It SHALL NOT merge on any stop and SHALL NOT close the issue. When its gate is clean, its pull request SHALL carry the same text as that of a `--review` run without a stop mode, and in a cloud session as that of any cloud run. When the mode stops while a Blocking or In-scope fix finding that is a security vulnerability is left, the run SHALL end without a push, as SHALL a run that would merge; other In-scope fix findings left SHALL be counted in the run report, which SHALL name the verify report that lists them. A run that carries `--in-chain`, with or without `--review`, SHALL fix Blocking findings only in every mode. The loop of `idd-all` and `next` SHALL follow the same rule for which findings are fixed.

An incomplete coverage line (`X / Y requirements addressed` with X lower than Y, or a round that records no such line) SHALL count as one Blocking finding in every rule of this table, the to-fix count included, so that the loop fixes it under the same stop rules and a stop merges only when the line is complete, as the close stage requires. When the round's reviewers line is incomplete (`R / T reviewers completed` with R lower than T), a stop that the table lets merge SHALL be answered without a merge, with that reason: a fix does not complete a degraded verify. A line SHALL count as complete only when the newest round and the latest gate read of the same report both record it complete, since reading a report again adds no round; a latest read that records nothing about the line (written by a gate from before this rule) does not confirm it. When the gate reads a recorded round's report again and finds a line incomplete, that round's record SHALL keep the line incomplete from then on, also after later rounds are recorded, while a read of it that is `unparseable` finds nothing about either line and SHALL leave the round's record as it was; and before the gate replaces the latest gate result, a line that result leaves incomplete (a value it does not carry included) SHALL be kept incomplete in the round of its report the same way, unless that result was `unparseable`, so that later rounds compare against it; the round's counts are not changed. A run without a stop mode SHALL keep its counts: the round summaries `next` gives for it do not add the coverage gap.

In every mode `next` SHALL answer stop without merging when the latest gate result is `unparseable` or holds a Rejected finding (a Rejected finding that a read of the newest round's report again finds counts, so the latest gate result keeps the read's Rejected count), and `exhaustive-all` has no round limit. A gate result read for a run whose run-state record was replaced while the gate was reading SHALL NOT be recorded: `init` writes a random `run_id`, every write and the deletion of the run state (by `init`, by the gate, by `next`'s fix answer and by `reset`) holds one per-issue lock, and the gate compares the `created_at` and `run_id` it read at its start with the record inside that lock. A gate result refused because the run state was replaced SHALL carry `replaced: true`, and so SHALL a `next` answer whose fix answer was refused for that reason; A gate that finds the record it read for deleted, and a `next` that finds it deleted before its locked re-read, SHALL answer the same way. Phase 4 SHALL stop the run on either, with or without a stop mode, SHALL NOT count, fix or push another round, and SHALL NOT run the abort cleanup (`reset`, `clear_unattended`), which belongs to the run that replaced it. Every merge and push SHALL also check the round record against the verify reports of the run: when a `## Verify: #N` report this account posted since the run began is not a round of the record, a round was not recorded and the close stage SHALL NOT merge, with or without a stop mode. `reset` with nothing to delete SHALL create nothing; when its lock cannot be taken it SHALL delete without it and warn. An `init` whose lock cannot be taken SHALL fail with a message and exit 3. A run-state record without a `verify_stop` field, or with a value that is not `null` or one of the three modes, SHALL be refused by `next` and by the close stage, never read as no stop mode. Reading the gate and `next` to write the PR body or the run report SHALL use their read-only form, which SHALL NOT change the round record or the fix answers: a report that appears after Phase 4 stopped is not a round, and the close stage does not merge on it. A gate result that `next` has already answered with fix (the same report on the same commit, or no report on the same commit) SHALL be answered stop without merging, in every run with or without a stop mode: a new round brings a new commit or a new report, and a round whose result was not recorded does not reuse the previous answer. When a finding to be fixed is a security vulnerability, `idd-all` SHALL stop without merging instead of fixing it, as for a run without a stop mode. When the run stops with a merge and findings remain, `idd-all` SHALL NOT change the branch for them: the commit that merges is the commit the last round reviewed, and the remaining findings SHALL be filed together as one follow-up issue. A merge allowed by this table SHALL require the Blocking, In-scope fix and LOW counts of the report the close stage re-reads to equal those of the last recorded round, and passes the same guardrails as a clean merge, including a complete coverage line and a complete reviewers line, which the verify gate SHALL read for every verdict, and it SHALL NOT leave an In-scope fix finding of severity CRITICAL, HIGH, P0 or P1 unfixed: the verify gate SHALL report their number, and the close stage itself SHALL refuse such a merge; a run with `--review` or `--in-chain`, or of type `meeting`, never merges.

With a stop mode a run SHALL fix findings and verify again on both paths, as the mode says. The run report SHALL state the stop mode, the number of rounds, the to-fix count of each round, and the reason `next` gave for stopping.

#### Scenario: early stops when the count stops falling and merges with no Blocking

- **GIVEN** a run with stop mode `early`
- **AND** rounds 1, 2 and 3 have to-fix counts 6, 4 and 4, and round 3 has 0 Blocking
- **WHEN** `close-stage.py next` runs after round 3
- **THEN** it answers stop with merge, giving the reason that the to-fix count did not fall (4 → 4)
- **AND** `idd-all` merges the commit round 3 reviewed and files one follow-up issue listing the 4 findings

#### Scenario: early stops with Blocking and does not merge

- **GIVEN** a run with stop mode `early`
- **AND** rounds 1 and 2 have to-fix counts 3 and 3, and round 2 has 1 Blocking
- **WHEN** `close-stage.py next` runs after round 2
- **THEN** it answers stop without merge, and the run stops at verified

#### Scenario: exhaustive-blocking reaches zero Blocking

- **GIVEN** a run with stop mode `exhaustive-blocking`
- **AND** rounds 1, 2 and 3 have `blocking` 2, 1 and 0, and round 3 has 3 In-scope fix findings
- **WHEN** `close-stage.py next` runs after round 3
- **THEN** it answers stop with merge, and the 3 findings are filed as one follow-up issue

#### Scenario: exhaustive-blocking stops when Blocking does not fall twice

- **GIVEN** a run with stop mode `exhaustive-blocking`
- **AND** rounds 1, 2 and 3 have `blocking` 2, 2 and 2
- **WHEN** `close-stage.py next` runs after round 3
- **THEN** it answers stop without merge; after round 2 it had answered fix

#### Scenario: exhaustive-all keeps going until nothing is left

- **GIVEN** a run with stop mode `exhaustive-all`
- **AND** round 6 has 0 Blocking and 1 In-scope fix finding that is LOW
- **WHEN** `close-stage.py next` runs after round 6
- **THEN** it answers fix
- **AND** when round 7 has 0 Blocking and 0 In-scope fix, it answers stop with merge

#### Scenario: A stop-mode merge needs a complete coverage line

- **GIVEN** a run with stop mode `early` whose rounds 1 and 2 each report 0 Blocking and 2 MEDIUM In-scope fix findings
- **AND** round 2's report says `3 / 5 requirements addressed`
- **WHEN** the close stage runs
- **THEN** it stops without merging, and the reason names the coverage line

#### Scenario: next fixes an incomplete coverage line before it merges

- **GIVEN** a run with stop mode `exhaustive-blocking` whose round 1 report has 0 Blocking findings, one LOW In-scope fix finding and `1 / 2 requirements addressed`
- **WHEN** `close-stage.py gate` reads it and `close-stage.py next` runs
- **THEN** `next` answers fix, and the reason names the coverage line
- **AND** when the round 2 report has 0 Blocking findings and a complete coverage line, `next` answers stop with merge

##### Example: an incomplete coverage line counts as one Blocking finding

| Mode | Rounds (`blocking,in_scope,low`); coverage of the last round | Answer |
| --- | --- | --- |
| `exhaustive-blocking` | `0,2,0`; incomplete | fix, to-fix count 3 |
| `early` | `0,1,1`; incomplete | fix, to-fix count 1 |
| `exhaustive-all` | `0,0,0`; incomplete | fix |
| `exhaustive-blocking` | `0,2,0` then `0,2,0`; complete | stop, merge |
| `exhaustive-blocking` | `1,0,0`, `1,0,0`, `0,0,0`; incomplete | stop, no merge, reason `(1 → 1 → 1)`, to-fix counts `1 1 1` |
| `early` | `0,1,0` then `0,0,0`; incomplete | stop, no merge, reason `(1 → 1)`, to-fix counts `1 1` |
| `exhaustive-blocking` | `0,0,0`; not recorded | fix |
| `exhaustive-blocking` | `0,0,0`; not recorded, while the latest read records it complete | fix |
| no stop mode | `0,2,0`; incomplete | the round's to-fix count stays 2 |
| `exhaustive-blocking` | `0,0,0`; complete, and the latest read records nothing about it | fix |

##### Example: the gate carries the coverage and reviewers lines to next

| Mode | Report the gate reads | Answer of `next` |
| --- | --- | --- |
| `exhaustive-blocking` | 0 Blocking, one LOW In-scope fix, `1 / 2 requirements addressed` | fix, naming the coverage line |
| `exhaustive-blocking` | then a second report, 0 Blocking, complete | stop, merge |
| `exhaustive-blocking` | 0 Blocking, one LOW In-scope fix, `4 / 5 reviewers completed` | stop, no merge, naming the degraded verify |
| `exhaustive-blocking` | a complete report, then the same report edited to `1 / 2 requirements addressed` and read again | one round; fix |
| `exhaustive-blocking` | a report with `1 / 2 requirements addressed`, then the same report edited to `1 / 1` and read again | one round; fix |
| `exhaustive-blocking` | a report with `4 / 5 reviewers completed`, then the same report edited to `6 / 6` and read again | stop, no merge |
| `exhaustive-blocking` | a report with `6 / 6 reviewers completed`, then the same report edited to `4 / 5` and read again, then a round 2 report | one round; stop, no merge, naming the degraded verify; round 1 keeps the reviewers line incomplete, also after round 2 is read (round 2 is recorded, and the latest gate result is its report) |
| `early` | round 1 with one MEDIUM In-scope fix finding and a complete coverage line, then the same report edited to `1 / 2` and read again; then a round 2 report with the same finding and a complete line | after round 1: fix, to-fix count 2, and round 1 keeps the line incomplete; after round 2: fix, to-fix counts `2 1` |
| `early` | round 1 with one MEDIUM In-scope fix finding whose latest read was written by a gate from before these lines (it carries neither line); then a round 2 report with the same finding and a complete line | after round 1: fix; after round 2: fix, to-fix counts `2 1`, and round 1 keeps both lines incomplete |
| `exhaustive-blocking` | a complete PASS report; then the same report edited to `1 / 2 requirements addressed` (unparseable for a PASS) and read again; then edited back and read again | stop with a merge; then one round, no merge, and round 1 keeps both lines complete; then stop with a merge |
| `exhaustive-blocking` | a report with 0 Blocking, one LOW In-scope fix finding and complete lines; then the same report edited to `1 / 2 requirements addressed` with a Rejected finding added, and read again | stop with a merge; then the latest gate result keeps a Rejected count of 1, and `next` stops without a merge, the reason naming the Rejected finding |
| `exhaustive-blocking` | three reports in a row, each with 0 Blocking, one LOW In-scope fix finding and `1 / 2 requirements addressed` | fix, fix, then stop without a merge, the reason naming `(1 → 1 → 1)` |
| `exhaustive-blocking` | a report read once, its latest gate result then rewritten as a gate from before these lines writes it (neither line), then the same report read again | one round; round 1 keeps both lines incomplete, and `next` does not merge |
| `exhaustive-blocking` | a report with a complete coverage line and `4 / 5 reviewers completed` | the latest gate result and round 1 each record the coverage line complete and the reviewers line incomplete |
| `exhaustive-blocking` | a report with `1 / 2 requirements addressed` and `4 / 5 reviewers completed`; then the same report edited to `1 / 1` and `6 / 6` and read again | the latest gate result and round 1 record both lines incomplete; then the latest gate result records both complete, while round 1 keeps both incomplete |
| `exhaustive-blocking` | a report with one LOW In-scope fix finding; then the same report edited so that the finding is Blocking and read again | one round; the gate reads 1 Blocking and no LOW In-scope fix, while round 1 keeps 0 Blocking, 1 In-scope fix and 1 LOW In-scope fix |

#### Scenario: A degraded verify does not merge

- **GIVEN** a run with stop mode `exhaustive-blocking` whose round reports 0 Blocking and `4 / 5 reviewers completed`
- **WHEN** `close-stage.py next` runs
- **THEN** it answers stop without merge, and the reason names the reviewers line

##### Example: an incomplete reviewers line stops without a merge

| Mode | Round | Reviewers line | Answer |
| --- | --- | --- | --- |
| `exhaustive-blocking` | `0,0,0` | incomplete | stop, no merge |
| `exhaustive-blocking` | `2,0,0` | incomplete | fix |
| `exhaustive-blocking` | `0,0,0` | recorded complete, incomplete when the same report is read again | stop, no merge |
| `exhaustive-blocking` | `0,0,0` | recorded complete, and the latest read records nothing about it | stop, no merge |
| `exhaustive-blocking` | `0,0,0` | not recorded, while the latest read records it complete | stop, no merge |

#### Scenario: The same report read twice is one round

- **GIVEN** a run whose round record holds 2 rounds
- **WHEN** `close-stage.py gate` reads round 2's report again
- **THEN** the round record still holds 2 rounds

#### Scenario: Flag over config, and values outside the three

- **GIVEN** the config sets `verify_stop.mode` to `early`
- **WHEN** `idd-all` runs with `--stop exhaustive-all`, with `--stop fast`, and, in another repository whose config sets the mode to `fast`, with no flag
- **THEN** the first run has stop mode `exhaustive-all`; the second stops before Phase 1 and names `early`, `exhaustive-blocking` and `exhaustive-all`; the third prints one line and runs without a stop mode

#### Scenario: A direct-commit run with a stop mode fixes on its own

- **GIVEN** the path is `direct-commit` and stop mode `early`
- **AND** verify round 1 reports 1 Blocking finding that is not a security vulnerability
- **WHEN** Phase 4 evaluates the result
- **THEN** `idd-all` fixes the finding, runs verify round 2, and asks `close-stage.py next` again

#### Scenario: A result already answered with fix stops the loop

- **GIVEN** a run with stop mode `early` whose round 1 has to-fix count 3, and `next` answered fix for it
- **WHEN** the next verify round posts no report and makes no commit, and the gate reads round 1's report again
- **THEN** `next` answers stop without merging, and the reason says that no new report or commit followed the fix answer

#### Scenario: A serious In-scope finding left unfixed is not merged

- **GIVEN** a run with stop mode `early` whose rounds 1 and 2 each report 0 Blocking and 2 In-scope fix findings, one of them HIGH
- **WHEN** the close stage runs after round 2
- **THEN** it stops without merging, and the reason names the HIGH In-scope fix finding

#### Scenario: exhaustive-all in a chain counts Blocking only

- **GIVEN** a run with stop mode `exhaustive-all` that carries `--in-chain`
- **AND** its round 1 has 0 Blocking and 2 In-scope fix findings
- **WHEN** `close-stage.py next` runs
- **THEN** it answers stop without merging, and the reason says the round has no Blocking finding

#### Scenario: The PR body reads the gate without recording a round

- **GIVEN** a run with stop mode `early` that stopped without a merge after round 2
- **AND** a new verify report appears on the same commit before Phase 5
- **WHEN** Phase 5 reads the gate and `next` in their read-only form to write the PR body
- **THEN** the round record still holds 2 rounds and `next` still answers stop
- **AND** the close stage stops without merging, because the newest report is not the round the stop mode judged

#### Scenario: A replaced run is not recorded, even within the same second

- **GIVEN** a gate that started reading for a run, and another `init` that replaced the run state with the same `created_at` before the gate recorded its round
- **WHEN** the gate records its result
- **THEN** nothing is written, and the gate answers `unparseable`

##### Example: the run state is identified and locked

| Situation | Result |
| --- | --- |
| the record has the gate's `created_at` and `run_id` | the round is recorded |
| same `created_at`, another `run_id` | refused: the run state was replaced |
| another process holds the run-state lock | the writer waits for it; a second exclusive lock cannot be taken |
| the record has no `verify_stop` field | `next` answers stop, undecided; the close stage stops |

#### Scenario: A replaced run stops

- **GIVEN** a run whose state another `/idd-all` replaced while its gate or its `next` was running
- **WHEN** Phase 4 reads the answers
- **THEN** the gate's or next's answer carries `replaced: true`, and Phase 4 stops without fixing

##### Example: replaced is marked and stops the run

| Situation | Answer | Phase 4 |
| --- | --- | --- |
| the gate read for a run whose `run_id` is no longer on disk | gate unparseable, `replaced: true` | stops |
| `next` re-reads a record with another `run_id` before writing its fix answer | stop, undecided, `replaced: true` | stops |
| `reset` while another process holds the run-state lock | waits for the lock, then deletes | — |
| the record the gate read for was deleted before it wrote | gate unparseable, `replaced: true` | stops, no cleanup |

#### Scenario: An unrecorded round blocks the merge

- **GIVEN** a run whose round record lacks one of the verify reports this account posted for the issue since the run began
- **WHEN** the close stage checks the merge
- **THEN** it does not merge, and says a round was not recorded

##### Example: an unrecorded round blocks the merge

| Reports of the run | Round record | Close stage |
| --- | --- | --- |
| report A | round with report A | the ledger does not refuse |
| reports A and B | round with report B only | refused: a round was not recorded |

#### Scenario: A stop mode decides how deep a --review run fixes

- **GIVEN** a run with stop mode `exhaustive-all` that carries `--review`
- **AND** its round 1 has 0 Blocking and 2 In-scope fix findings
- **WHEN** `close-stage.py next` runs, `idd-all` fixes both findings, and round 2 leaves no finding
- **THEN** `next` answers fix after round 1 and stop without merging after round 2, and the close stage merges nothing

##### Example: what a run that never merges fixes

| Flags | Mode | Rounds (`blocking,in_scope,low`) | Answer | To-fix counts |
| --- | --- | --- | --- | --- |
| `--review` | `exhaustive-all` | `0,2,0` | fix | `2` |
| `--review` | `exhaustive-all` | `0,1,1` | fix | `0` |
| `--review` | `exhaustive-all` | `0,2,0` then `0,0,0` | stop, no merge | `2 0` |
| `--review` | `early` | `0,3,1` | fix | `2` |
| `--review` | `early` | `0,3,0` then `0,3,0` | stop, no merge | `3 3` |
| `--review` | `exhaustive-blocking` | `1,3,0` | fix | `4` |
| `--review` | `exhaustive-blocking` | `0,3,0` | stop, no merge | `3` |
| `--review` | no stop mode | `0,3,0` | stop, no merge | `0` |
| `--review` | no stop mode, unattended | `1,3,0` then `1,3,0` | stop, no merge | `1 1` |
| `--in-chain`, with or without `--review` | none, or any of the three | `0,3,0` | stop, no merge | `0` |

##### Example: the pull request text of a clean run that does not merge

| Run | Mode | Verify box | Text |
| --- | --- | --- | --- |
| `--review` | none, or any of the three | ticked | ready to merge; this run carries `--review`: no automatic merge |
| cloud session | none, or `exhaustive-all` | ticked | ready to merge; it never merges or closes, and its verify is Claude-only |
| neither | `early`, and `next` answered stop without a merge | not ticked | the stop mode stops without a merge, with the reason; a person decides |

##### Example: a security finding left when the mode stops

| Flags | `next` answers | The security finding is | The run |
| --- | --- | --- | --- |
| `--review` | stop, no merge | In-scope fix | ends without a push |
| `--review` | stop, no merge | Blocking | ends without a push |
| none | stop, merge | In-scope fix | ends without a push |
| `--review` | stop, no merge | Follow-up | goes on |
| `--in-chain`, with or without `--review` | stop, no merge | In-scope fix | goes on |

### Requirement: The spec preflight is asked before anything is made

`idd-all` SHALL run `scripts/spec-preflight-early.sh` after it printed the path and before it writes the unattended marker, takes the tree lock, or makes a branch. The helper SHALL ask `spec-change.py preflight`, the one `idd-implement` asks, and write nothing. Rest mode SHALL ask before the run starts, where every answer is one line and none stops the run, because the queue can hold issues that need no spec, and again for each issue it hands out, where a stop is the stop of that issue; a batch of named issues SHALL ask once, with every issue; `idd-all-chain` SHALL ask once, before its cluster branch, and its sub-runs SHALL NOT ask.

The helper SHALL stop (exit 3) only on an answer that is certain to stop code work later: `init-openspec` while `spec-change.py` has no `init` subcommand, `linked-worktree`, or `install-spectra` in an unattended run or when npm cannot install it. `idd-all` always asks the helper as an unattended run; when the answer is `install-spectra` and npm can install it, it SHALL ask the person whether to install it (capability `run-questions`), and after a yes install it and ask the helper again. `init-openspec` with such a subcommand SHALL go on (the run makes the directory on the branch of the issue), and so SHALL `declined` (the configuration says the repository writes no spec). It SHALL go on (exit 0, with one line) in every other case, among them an answer or a permission that could not be read, and SHALL go on when one of the issues is a meeting, which writes no spec. An issue is a meeting when its latest trusted Diagnosis says so or, when it has none, when its own text gives the type meeting. A missing argument is exit 2 and SHALL NOT read as go on.

#### Scenario: a repository without a spec directory

- **WHEN** an unattended `/idd-all #5` starts in a repository you can write to that has no spec directory, with a `spec-change.py` that cannot make one
- **THEN** the run stops in Phase 0 with the message of the preflight
- **AND** no Diagnosis was posted, and no branch, marker or lock was made

##### Example: what the spec preflight of Phase 0 does

| repository | issue | interaction | exit |
| --- | --- | --- | --- |
| has a spec directory | any | any | 0 |
| no write access | any | any | 0 |
| the permission cannot be read | any | any | 0 |
| no spec directory, and `spec-change.py` cannot make it | code work, or none given | any | 3 |
| no spec directory, and `spec-change.py` has `init` | any | any | 0 |
| the configuration says no spec | any | any | 0 |
| no spec directory | its Diagnosis says meeting | any | 0 |
| no spec directory | no Diagnosis, its text says meeting | any | 0 |
| no spec directory | its text says meeting, its Diagnosis says bug | any | 3 |
| no Spectra | code work | unattended | 3 |
| no Spectra, npm can install it | code work | attended | 0 |
| Spectra missing or not working, npm is no remedy | code work | attended | 3 |
| a linked worktree | code work | any | 3 |
| no spec directory | rest mode, before it knows its issues | unattended | 0 |

### Requirement: Changing the branch keeps the files git ignores

Every `git checkout` that changes the branch, and every `git merge`, that a skill or a script of the plugin runs or tells a person to run SHALL carry `--no-overwrite-ignore`. `git pull` and `git switch` SHALL NOT be used for it: a fetch and such a merge take the place of the first. When git refuses, the step SHALL stop with git's reason, which names the files, and SHALL NOT go on as if the branch had changed.

#### Scenario: a file git ignores stands where the other branch tracks one

- **WHEN** a step returns to the default branch, which tracks `conf`, while `conf` is an ignored file of the working tree
- **THEN** the step stops, names `conf`, and `conf` has the content it had

##### Example: a file git ignores is in the way

| step | `conf` is ignored here and tracked there | result | `conf` |
| --- | --- | --- | --- |
| `idd-verify` checks out the head of a pull request | yes | stops on the branch it was on | as it was |
| `idd-verify` checks out the head of a pull request | no | the head is checked out, detached | absent |

### Requirement: A run whose Codex quota is used up says so at the start and reaches the pull request

`idd-all` SHALL probe the cross-model seat once before it diagnoses or implements anything, outside a cloud session and outside a sub-run of a chain: `close-stage.py init --codex-call <codex-call>` runs the probe and writes into the run state whether the quota was used up. It SHALL tell the person when it was. A run whose run state says so SHALL NOT be merged by the close stage, and `next` SHALL answer no merge for it, also when a later verify round has the cross-model seat again; only a person's recorded decision (`--accept-report`) merges it, and where the round to be merged lacks the seat, only a decision that names the missing seat (requirement "A decision can merge a round without the cross-model seat"). The run SHALL then go on, on both paths: it passes `--accept-no-cross-model` to `idd-verify`, so that the round runs with the other reviewers, the report says which seat is missing, and the pull request is opened; the close stage does not merge such a run by itself. Unless the person gave the flag, the run SHALL also print the question whether to go on without the seat, and SHALL not wait for it; a person who answers no ends the run. Any other answer of the probe changes nothing.

When `idd-verify` ends with `Verify stopped:`, nothing was verified: `idd-all` SHALL run neither the gate nor `next`, SHALL make no fix, and SHALL push nothing.

#### Scenario: A run overnight on an account without quota

- **GIVEN** an unattended run and a quota that is used up until the next morning
- **WHEN** the run starts
- **THEN** it says so first, the pull request is open at the end with a report that lacks the cross-model seat, and nothing was merged

##### Example: a run whose Codex quota is used up

| The person gave `--accept-no-cross-model` | Asked | Passed to `idd-verify` |
| --- | --- | --- |
| no | yes, without waiting | yes |
| yes | no | yes |

##### Example: a run that started with the Codex quota used up

| Start-up probe | Later round | Close stage | `next` |
| --- | --- | --- | --- |
| quota used up | clean, with the cross-model seat | does not merge | merge false |
| available | clean | merges | merge true |

## REMOVED Requirements

### Requirement: Attended interaction permits sub-skill questions

**Reason**: no run of `idd-all` is attended any more: on both paths a run prints its questions, goes on and waits once (#918).

**Migration**: capability `run-questions`.

### Requirement: No silent timeout on sub-skill questions

**Reason**: no run of `idd-all` is attended any more: on both paths a run prints its questions, goes on and waits once (#918).

**Migration**: capability `run-questions`.
