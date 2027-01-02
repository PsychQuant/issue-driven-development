## MODIFIED Requirements

### Requirement: Mode resolution from pr_policy and flags

`idd-all` SHALL resolve a `(path, interaction)` tuple at Phase 0.5 from the existing `pr_policy` config field, `--pr` / `--no-pr` per-invocation flags, and the `--in-chain` flag, which `idd-all` itself gives to the issues of its chain. The two axes MUST derive from a single source of truth — either `pr_policy` or `--in-chain` — to prevent duplicate config surfaces.

Resolution precedence (first match wins):

1. `--in-chain` flag → `(direct-commit, unattended)` — the tuple of an issue that a chain runs
2. `--pr` flag → `(PR, unattended)`
3. `--no-pr` flag → `(direct-commit, attended)`; in a Claude Code cloud session (capability `cloud-session-runtime`) it does not count, the cloud rule below applies, and the notice says that it was overridden
4. Fork detected (`gh repo view --json isFork` returns true) → `(PR, unattended)` regardless of config
5. `pr_policy: always` → `(PR, unattended)`
6. `pr_policy: never` → `(direct-commit, attended)`
7. `pr_policy: ask` (explicitly set) → `AskUserQuestion`; first answer locks the tuple for the invocation. In rest mode (capability `idd-all-rest`) the question is asked once, before the run starts, and is which path the whole run takes
8. `pr_policy` absent (no config file, or field missing) → `(PR, unattended)` — v2.40.0 backward-compat default; protects existing `/loop` automation callers from interactive hang

A Claude Code cloud session is looked at between steps 3 and 4: it resolves to `(PR, attended)` when a person attends it and to `(PR, unattended)` otherwise, whatever the repository and `pr_policy` say, because a commit that was not pushed is lost with the container. The run then stops at verified as with `--review`.

The resolved tuple MUST be printed as a one-line notice before any state-mutating action, e.g. `→ Path: direct-commit (attended) — pr_policy=never` or `→ Path: direct-commit (unattended) — flag=--in-chain`.

In a Claude Code cloud session `--in-chain` MUST be refused, because its commits are not pushed.

The `--in-chain` flag MUST NOT be combined with `--pr` or `--no-pr` in the same invocation. Combining them MUST cause `idd-all` to abort with a conflict error before Phase 0.3 universal pre-flight gates run.

When tuple is `(direct-commit, unattended)` resolved from `--in-chain`, `idd-all` Phase 0.5 MUST skip PR-mode branch creation (no `git checkout -b idd/<N>-<slug>`) and remain on the current branch, which MUST be the branch of a chain that has this issue in flight (`chain-queue.py check`); otherwise the run MUST stop before anything is made. Push and PR creation MUST be skipped entirely: the run of the root opens one pull request when its chain has ended.

#### Scenario: explicit --no-pr flag

- **WHEN** user invokes `idd-all #42 --no-pr`
- **THEN** `idd-all` resolves `(path, interaction) = (direct-commit, attended)`
- **AND** prints `→ Path: direct-commit (attended) — flag=--no-pr` before Phase 1

#### Scenario: pr_policy=never config

- **GIVEN** `.claude/issue-driven-dev.local.json` contains `"pr_policy": "never"`
- **WHEN** user invokes `idd-all #42` with no `--pr` / `--no-pr` flag
- **THEN** `idd-all` resolves `(path, interaction) = (direct-commit, attended)`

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

#### Scenario: explicit ask requires user choice

- **GIVEN** `.claude/issue-driven-dev.local.json` contains `"pr_policy": "ask"` (explicitly set, not omitted)
- **AND** user invokes `idd-all #42` with no `--pr` / `--no-pr` flag
- **AND** the repo is not a fork
- **WHEN** Phase 0.5 mode resolution runs
- **THEN** `idd-all` invokes the `AskUserQuestion` Claude tool with two options (PR vs direct-commit)
- **AND** the first answer locks the tuple for the invocation

#### Scenario: in-chain flag resolves to chain-context tuple

- **GIVEN** `idd/28-foo` is checked out, and the chain of #28 has #34 in flight on it
- **WHEN** the run of #28 invokes `idd-all #34 --in-chain`
- **THEN** `idd-all` resolves `(path, interaction) = (direct-commit, unattended)`
- **AND** prints `→ Path: direct-commit (unattended) — flag=--in-chain` before Phase 1
- **AND** Phase 0.5 PR-mode branch creation is skipped; the invocation remains on `idd/28-foo`
- **AND** sub-skills receive an `UNATTENDED MODE` directive suppressing `AskUserQuestion`
- **AND** PR creation is skipped (the run of #28 opens the pull request later)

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
| `true` | `1` | none | `never` | `(PR, attended)` |
| `true` | unset | none | `never` | `(PR, unattended)` |
| `true` | `1` | none | `always` | `(PR, attended)` |
| `true` | `1` | `--no-pr` | `always` | `(PR, attended)`, and the notice says that `--no-pr` was overridden |
| `true` | `1` | `--pr` | `never` | `(PR, unattended)` |
| `true` | `1` | `--in-chain` | `never` | stops |
| unset | unset | `--no-pr` | `always` | `(direct-commit, attended)` |
| unset | unset | `--in-chain` | `always` | `(direct-commit, unattended)` |

- **GIVEN** the environment, flag and config of the row
- **WHEN** the resolution block of Step 0.5 runs
- **THEN** it ends with the result of the row

### Requirement: Clean verify leads to merge and close

After verify, `idd-all` SHALL ask the verify gate whether the latest verify round is clean. When the gate reports `clean` (for a run with a stop mode: when requirement "A configured stop mode decides when the fix loop stops and whether the run merges" allows the merge), the path is `PR`, and every merge guardrail passes, `idd-all` SHALL squash-merge the PR, fetch the remote default branch, and invoke `/idd-close #<N>` with the orchestrated directive, without asking the user first. When the path is `direct-commit`, the push-then-close behaviour of the requirement "Direct-commit path stays on current branch and skips PR" applies. `idd-all` SHALL NOT merge or close when the run carries `--review`, when it runs with `--in-chain` (the run of the root merges and closes for the whole chain, capability `idd-all-chain`), or when the issue type is `meeting`. Every check that guards the merge or the push SHALL run in the same process as the merge or the push, and the run's flags SHALL be read from a run-state record written when the mode is resolved, not from shell state or the model's memory. Every value in that record SHALL be given explicitly when it is written (a lost value is an error, never a default that allows merging); a missing or foreign record, or one more than 24 hours old, SHALL stop the close stage. The age is measured from the last verify round the record holds, or from the record's creation when it holds none, so that a long run is not stopped by its own length. A run without a stop mode, which has two rounds at most, SHALL also stop when its record was created more than 7 days ago. The age SHALL be checked when the close stage starts and again right before the merge or the push. What happened after the run began is read from the record's creation, whatever its age. The close stage SHALL also stop when the run was downgraded from the PR path (a missing ralph-loop), when the issue's author or the last editor of its body lacks write access to the repository, when the fetch or push URL of the clone's `origin` is not `github.com/<repo>`, and when a workflow publishes on a push to the default branch. Publishing detection is a named limit (maintainer decision after verify round 7): it reads the workflow files for a list of known publishing steps and treats a trigger it cannot read as publishing, so a release path that is not on the list (a `make` target, `rsync`, a remote action, a script at the repository root) is not detected and the merge publishes. A repository whose merges publish in such a way SHALL be run with `--review`.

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
- **THEN** that run neither merges nor closes; the close stage of the root does, when every issue of the chain passes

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

### Requirement: Unattended fix loop covers in-scope findings with a two-round limit

This requirement applies to a run without a stop mode; a run with one follows requirement "A configured stop mode decides when the fix loop stops and whether the run merges". When the resolved interaction is `unattended` and the verify gate reports `not_clean`, `idd-all` SHALL fix every Blocking finding, and every In-scope fix finding unless the run carries `--review` (such a run never merges and keeps the Blocking-only scope), in the same branch and run verify again, for at most 2 verify rounds in total (one fix pass between them). The number of rounds already run SHALL be read from the run-state record, not from the model's memory; every new commit the verify gate judged, and every new report on the same commit, counts as one round, also when its report was missing or could not be read or the fix pass made no commit. The close stage SHALL stop, without merging, an unattended run without a stop mode whose record holds more than 2 rounds, or whose newest verify report is not in the record, an empty record included, or whose record holds fewer attempts than rounds. When the run-state record cannot be read, or `next` answers undecided (its printed answer carries `decided: false`) with nothing recorded yet (round 0), a run without a stop mode SHALL count its rounds itself, as before the record existed, and from that round on SHALL keep counting itself for the rest of the run, not taking `next`'s count again (next counts only the rounds it recorded); the run stops at its own limit. Such a run has a round that is not in the record, so the close stage does not merge it. An undecided answer at a later round (next could not record a fix answer) is a stop that Phase 4 takes as it is. If the gate still reports `not_clean` after the second verify round, `idd-all` SHALL stop at verified without merging or closing. When the resolved interaction is `attended`, `idd-all` SHALL NOT fix findings automatically; it SHALL hand the findings back to the user, and merge and close only follow a later round that the gate reports `clean`. When the gate reports `clean` with `low_in_scope` above zero, `idd-all` SHALL NOT change the branch for those findings (the commit that merges is the commit the round reviewed); it SHALL file them together as one follow-up issue before the close stage.

#### Scenario: an issue of a chain fixes what its root would fix

- **GIVEN** #21 runs in the chain of #7, without a stop mode
- **WHEN** its first round has 0 Blocking and one MEDIUM In-scope fix finding
- **THEN** `next` answers fix; with `--review` it answers stop, and the chain is not merged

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

#### Scenario: Attended run with findings

- **GIVEN** resolved interaction is `attended`
- **AND** verify reports 1 Blocking finding
- **WHEN** Phase 4 evaluates the result
- **THEN** `idd-all` reports the finding to the user and makes no automatic fix commit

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

### Requirement: A configured stop mode decides when the fix loop stops and whether the run merges

A run has a stop mode when the `--stop <mode>` flag of `idd-all`, or else the `verify_stop.mode` field of the resolved IDD config, names one of `early`, `exhaustive-blocking` or `exhaustive-all`. The flag takes precedence over the config. A flag with any other value SHALL stop `idd-all` before Phase 1 with a message naming the three values; so SHALL a `--stop` given more than once, and a bare `--stop` followed by another flag, which is never taken as its value. A config value outside the three SHALL be treated as no stop mode, and `idd-all` SHALL print one line saying so. The resolved mode, or its absence, SHALL be written into the run-state record when the mode is resolved and SHALL be read from there afterwards.

Each time `close-stage.py gate` reads a verify report that has not been read in this run, it SHALL append one round to the round record of the run-state record: the round number, the reviewed commit, the counts `blocking`, `in_scope` and `low_in_scope`, and whether the report's coverage line and reviewers line are complete; the latest gate result SHALL carry the two as well. Reading the same report again SHALL NOT add a round. The to-fix count of a round is `blocking + in_scope - low_in_scope`; for a run that carries `--review` and has no stop mode, it is `blocking`.

After each round of a run with a stop mode, `idd-all` SHALL ask `close-stage.py next` whether to fix and verify again, and SHALL follow its answer; the model SHALL NOT decide this itself. `next` SHALL answer from the run-state record only (the mode, the round record and the latest gate result among it, and the other parts of it the rules below name, such as earlier `fix` answers and `--review` or `--in-chain`):

| Mode | Stops when | Merges on that stop |
|---|---|---|
| `early` | the to-fix count is 0, or, from round 2 on, it is not lower than the previous round's | when `blocking` is 0 |
| `exhaustive-blocking` | `blocking` is 0, or `blocking` was not lower than the previous round's in each of the last two rounds | when `blocking` is 0 |
| `exhaustive-all` | `blocking` is 0 and `in_scope` is 0, LOW findings included | always |

`--review` and the stop mode are two settings. A run that carries `--review` and has a stop mode, from the flag or from the config, SHALL stop where the table says and SHALL fix the same findings as a run without `--review`: Blocking and In-scope fix. It SHALL NOT merge on any stop and SHALL NOT close the issue. When its gate is clean, its pull request SHALL carry the same text as that of a `--review` run without a stop mode, and in a cloud session as that of any cloud run. When the mode stops while a Blocking or In-scope fix finding that is a security vulnerability is left, the run SHALL end without a push, as SHALL a run that would merge; other In-scope fix findings left SHALL be counted in the run report, which SHALL name the verify report that lists them. A run that carries `--in-chain` SHALL follow the same rules as the run its chain belongs to, and its merge answer is the close stage's to use: it does not merge by itself. The loop of `idd-all` and `next` SHALL follow the same rule for which findings are fixed.

An incomplete coverage line (`X / Y requirements addressed` with X lower than Y, or a round that records no such line) SHALL count as one Blocking finding in every rule of this table, the to-fix count included, so that the loop fixes it under the same stop rules and a stop merges only when the line is complete, as the close stage requires. When the round's reviewers line is incomplete (`R / T reviewers completed` with R lower than T), a stop that the table lets merge SHALL be answered without a merge, with that reason: a fix does not complete a degraded verify. A line SHALL count as complete only when the newest round and the latest gate read of the same report both record it complete, since reading a report again adds no round; a latest read that records nothing about the line (written by a gate from before this rule) does not confirm it. When the gate reads a recorded round's report again and finds a line incomplete, that round's record SHALL keep the line incomplete from then on, also after later rounds are recorded, while a read of it that is `unparseable` finds nothing about either line and SHALL leave the round's record as it was; and before the gate replaces the latest gate result, a line that result leaves incomplete (a value it does not carry included) SHALL be kept incomplete in the round of its report the same way, unless that result was `unparseable`, so that later rounds compare against it; the round's counts are not changed. A run without a stop mode SHALL keep its counts: the round summaries `next` gives for it do not add the coverage gap.

In every mode `next` SHALL answer stop without merging when the latest gate result is `unparseable` or holds a Rejected finding (a Rejected finding that a read of the newest round's report again finds counts, so the latest gate result keeps the read's Rejected count), and `exhaustive-all` has no round limit. A gate result read for a run whose run-state record was replaced while the gate was reading SHALL NOT be recorded: `init` writes a random `run_id`, every write and the deletion of the run state (by `init`, by the gate, by `next`'s fix answer and by `reset`) holds one per-issue lock, and the gate compares the `created_at` and `run_id` it read at its start with the record inside that lock. A gate result refused because the run state was replaced SHALL carry `replaced: true`, and so SHALL a `next` answer whose fix answer was refused for that reason; A gate that finds the record it read for deleted, and a `next` that finds it deleted before its locked re-read, SHALL answer the same way. Phase 4 SHALL stop the run on either, with or without a stop mode, SHALL NOT count, fix or push another round, and SHALL NOT run the abort cleanup (`reset`, `clear_unattended`), which belongs to the run that replaced it. Every merge and push SHALL also check the round record against the verify reports of the run: when a `## Verify: #N` report this account posted since the run began is not a round of the record, a round was not recorded and the close stage SHALL NOT merge, with or without a stop mode. `reset` with nothing to delete SHALL create nothing; when its lock cannot be taken it SHALL delete without it and warn. An `init` whose lock cannot be taken SHALL fail with a message and exit 3. A run-state record without a `verify_stop` field, or with a value that is not `null` or one of the three modes, SHALL be refused by `next` and by the close stage, never read as no stop mode. Reading the gate and `next` to write the PR body or the run report SHALL use their read-only form, which SHALL NOT change the round record or the fix answers: a report that appears after Phase 4 stopped is not a round, and the close stage does not merge on it. A gate result that `next` has already answered with fix (the same report on the same commit, or no report on the same commit) SHALL be answered stop without merging, in every run with or without a stop mode: a new round brings a new commit or a new report, and a round whose result was not recorded does not reuse the previous answer. When a finding to be fixed is a security vulnerability, `idd-all` SHALL stop without merging instead of fixing it, as for a run without a stop mode. When the run stops with a merge and findings remain, `idd-all` SHALL NOT change the branch for them: the commit that merges is the commit the last round reviewed, and the remaining findings SHALL be filed together as one follow-up issue. A merge allowed by this table SHALL require the Blocking, In-scope fix and LOW counts of the report the close stage re-reads to equal those of the last recorded round, and passes the same guardrails as a clean merge, including a complete coverage line and a complete reviewers line, which the verify gate SHALL read for every verdict, and it SHALL NOT leave an In-scope fix finding of severity CRITICAL, HIGH, P0 or P1 unfixed: the verify gate SHALL report their number, and the close stage itself SHALL refuse such a merge; a run with `--review` or `--in-chain`, or of type `meeting`, never merges.

With a stop mode, an attended run SHALL fix findings and verify again as an unattended run does, and SHALL ask the user only where a sub-skill asks in attended interaction; without a stop mode it hands the findings back as before. The run report SHALL state the stop mode, the number of rounds, the to-fix count of each round, and the reason `next` gave for stopping.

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

#### Scenario: An attended run with a stop mode fixes on its own

- **GIVEN** resolved interaction is `attended` and stop mode `early`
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

#### Scenario: exhaustive-all counts In-scope fixes in a chain too

- **GIVEN** a run with stop mode `exhaustive-all` that carries `--in-chain`
- **AND** its round 1 has 0 Blocking and 2 In-scope fix findings
- **WHEN** `close-stage.py next` runs
- **THEN** it answers fix, as for a run without `--in-chain`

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
| `--in-chain` | none, or any of the three | as the same run without `--in-chain` | the same answer, no merge | the same counts |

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

### Requirement: The close stage deletes the run's merged branch

After `close-stage.py run` merged the pull request of a run, and after the `/idd-close` call that follows it has returned (whether or not it closed the issue), `idd-all` SHALL run `close-stage.py delete-branch --cwd <clone> --repo <owner/repo> --issue <N>` without asking the user first. `idd-all` SHALL NOT run it for a run whose close stage did not merge a pull request: a run that carries `--review`, an issue of a chain (the run of the root does it once), a `direct-commit` run, a `meeting` issue, or a run whose close stage stopped.

A run deletes its merged branch unless it was told to keep it. `idd-all` SHALL take `keep` from the flag `--keep-branch`, or else from the field `merged_branch` of the resolved IDD config (the first IDD config file found walking up from the clone; a config file further up, the user's own included, is not read), whose values are `delete` and `keep`: an absent field is `delete`, and any other value is `keep` with a warning that names the value. A config file that is not exactly one JSON object (an empty file, a file with only whitespace, several JSON values, a value that is not an object, text that is not JSON) is `keep` with a warning too: only no config file, or one object without the field, is `delete`. The flag takes precedence over the config. An argument that begins with `--keep` and is not exactly `--keep-branch` SHALL stop `idd-all` before Phase 1 with a message that names `--keep-branch`, so that a mistyped flag does not end in a deletion. The parsing block SHALL stop by itself, with exit status 64: it SHALL NOT rely on a function defined outside the block. `close-stage.py init` SHALL require `--merged-branch delete|keep` and SHALL write the value to the run-state record as `merged_branch`; without it, or with another value, `init` SHALL fail with a usage error and write no record.

`delete-branch` SHALL print one JSON line and SHALL act only on the result record that `close-stage.py run` wrote. It SHALL exit 3 with `"status": "skipped"` and a reason, and delete nothing, when: there is no result record; its status is not `merged`; the run-state record cannot be read, names another repository or issue, has no `merged_branch` field, or has one whose value is neither `delete` nor `keep` (the reason names that value); the result record does not carry the `run_id` of the run-state record (a record of another run, or one written by an older close stage); the path in the run-state record is not `PR`; the branch the run-state record names is the default branch, is not a plain branch name, or is a name `git check-ref-format --branch` rejects; the default branch it names is not a plain branch name or is a name `git check-ref-format --branch` rejects; or the result record does not name the pull request and the verified commit. An error `delete-branch` did not expect, raised before either branch was touched, ends the same way, with the error in the reason. When the run-state record holds `keep`, it SHALL exit 0 with `"status": "kept"` and delete nothing.

Otherwise it SHALL read again the pull request the result record names, and SHALL keep both branches, giving the reason, unless the pull request is `MERGED`, is not from a fork, its head branch is the branch of the run-state record, and its head commit is the verified commit of the result record. A pull request that cannot be read counts as not passing. It SHALL keep both branches as well, and fetch nothing, when a fetch URL or a push URL of the clone's `origin` is not `github.com/<repo>`; the reason it gives SHALL NOT carry the user and password part of a URL, nor the user part of an SCP-like address (`user@host:path`). The same holds for the reason `close-stage.py run` gives when it stops on `origin`. Every check that guards a deletion SHALL run in the same process as that deletion.

The remote branch: when the remote cannot be read, the branch is kept (a branch an earlier call recorded as `deleting` or `unknown` is recorded as `unknown`, see below); when `origin` has no branch of that name, it is recorded as `absent`, and no pull request is listed. Otherwise `delete-branch` SHALL first list the open pull requests of the repository that use the branch as their head branch, and then those that use it as their base branch (a pull request from a fork whose head branch has the same name is not one of the first kind; one from a fork based on the branch is one of the second), and SHALL keep the branch, naming the pull request, when there is one, when a list cannot be read, or when a list holds as many entries as were asked for before pull requests from forks are left out (the reason says that the list stopped at that number): GitHub closes an open pull request whose head branch is deleted and changes the base of a pull request that was based on it, and restoring the branch undoes neither. When the first list names a pull request, the second is not needed. After the lists it SHALL fetch the default branch and read the workflows on it (GitHub starts a workflow for the `delete` event only from a file on the default branch), and SHALL keep the remote branch, with the reason, when one of them is declared for `delete`, when the events of one cannot be read, or when the workflows cannot be read; which of them publish is not judged. Then it SHALL read the remote branch again: with a tip other than the pull request's head commit it is kept, naming the two commits. Otherwise it SHALL run `git push --force-with-lease=refs/heads/<branch>:<head commit> origin --delete refs/heads/<branch>`, which deletes only while the tip is still that commit, and record `deleted`. When the push exits non-zero, it SHALL read the remote again and record `kept` when the branch is still there (with git's message, or with the commit the tip moved to), `deleted` when it is gone, and `unknown` with git's message when the remote cannot be read. `delete-branch` SHALL pass no other `--force` option to git. Named limit: there is no lock between listing the open pull requests and the deletion either, so a pull request opened in that interval with the branch as its head branch or its base branch is closed or moved to another base.

The local branch: when the clone has no branch of that name, it is recorded as `absent`; it is kept when the name is a symbolic ref (deleting through it would delete the branch it points to), when its tip is not the pull request's head commit, when a worktree other than the one `--cwd` names has it checked out, when a worktree of the repository is in the middle of a rebase of it (such a worktree is on no branch; git keeps the name in `rebase-merge/head-name` or `rebase-apply/head-name`; anything but a file that is known not to be there, when one of them cannot be read, counts as such a rebase), and when git cannot say whether the branch exists or what its tip is: that is not `absent`. When the clone is on that branch, `delete-branch` SHALL first check out the default branch, and SHALL keep the branch when the checkout exits non-zero; `now_on` then records where the clone is (a checkout that exits non-zero after it switched, as when a `post-checkout` hook fails, leaves the clone on the default branch). After the checkout it SHALL fetch the default branch with a refspec that names it, so that `origin/<default>` moves whatever the clone's own refspec says, SHALL fast-forward the default branch to `origin/<default>` and record in `default_updated` whether the default branch afterwards holds `origin/<default>` as just fetched: `true` when it was fast-forwarded or already held it (a local default branch ahead of `origin` holds it), `false` when the fetch or the fast-forward failed or `delete-branch` did not check out the default branch. A fast-forward that fails does not keep the branch. The checkout and the fast-forward SHALL NOT overwrite a file of the working tree that git does not track, ignored files included: git is run with `--no-overwrite-ignore`, so a checkout or a fast-forward that would overwrite such a file fails instead. It SHALL delete the branch with `git update-ref --no-deref -d refs/heads/<branch> <head commit>`, which deletes only while the tip is still that commit (and, when the name has become a symbolic ref after the checks, deletes that ref and not the branch it points to), and SHALL remove the branch's section from the clone's git config; a section that is still there afterwards is reported in `branch_cleanup` as `config_section`, with git's message. Named limit: a commit that only the reflog of the local branch holds goes with the branch. Named limit, for the merge as well as for the deletion: the check of `origin` compares the text of its URLs, so an SSH configuration that sends `github.com` to another host is not seen.

Before it deletes either branch, `delete-branch` SHALL write to the result record that it is about to delete that branch: `branch_cleanup` with that branch recorded as `deleting` and with its command in `restore`. The write passes the same checks as the final one (the record still has status `merged`, the same pull request, verified commit and `run_id`). When it cannot be written, that branch SHALL be kept with the reason.

`delete-branch` SHALL write its outcome to the result record under `branch_cleanup`: the branch, the commit, the pull request, `remote` (`deleted`, `absent`, `kept` or `unknown`) and `local` (`deleted`, `absent` or `kept`), a reason for each `kept` and `unknown`, the branch the clone is on afterwards (`now_on`: the branch name, `HEAD` when the clone is on no branch, `unknown` when that cannot be read), `default_updated`, and `restore`, the commands that bring back what was deleted, and a remote branch recorded as `unknown`. A branch that an earlier `delete-branch` call of the same run deleted (the result record already holds a `branch_cleanup` for the same branch, commit and pull request that records `deleted` for it) SHALL NOT be handled again and SHALL stay recorded as `deleted`, so that `restore` keeps the command that brings it back; a branch of that name that exists again is left as it is. A branch the record holds as `deleting` (an earlier call ended between recording it and writing its outcome), and a remote branch it holds as `unknown`, SHALL be recorded as `deleted`, with its command kept in `restore`, when it is gone; when it still exists it is handled again. Such a remote branch SHALL be recorded as `unknown`, not `kept`, when the remote cannot be read, and when the pull request or `origin` does not pass the checks above (nothing is asked of `origin` then); such a local branch is recorded as `deleted` when it is gone and `kept` otherwise. It SHALL leave every other field of the result record as it was, the `status` included, and SHALL exit 0 whenever it reached the checks of the two branches, also when a deletion failed or a branch was kept. `restore` holds, in this order, `git fetch origin refs/pull/<P>/head:refs/heads/<branch>` when the local branch was deleted, or was absent while the remote branch was deleted or is `unknown`, and `git push origin <head commit>:refs/heads/<branch>` when the remote branch was deleted or is `unknown`: the push names the commit that `branch_cleanup` records, never the local branch, which can hold commits that were never pushed. `restore` is empty when nothing was deleted. Its commands are meant for the clone `--cwd` names, which holds the head commit. When the outcome cannot be written to the result record after the branches were handled (the record changed in the meantime, or the file cannot be read back or written), the printed line SHALL carry `result_file` with the reason, and the exit code stays 0. Named limit: when the process ends after it recorded `deleting` and before it wrote the outcome, the record says `deleting` for that branch until another call; whether the branch was deleted is then not known from the record, and `restore` has its command. Named limit: restoring depends on GitHub keeping `refs/pull/<P>/head` for a merged pull request, which is observed behaviour and not a guarantee of this specification.

When `delete-branch` ran, the Phase 6 report SHALL state under `Done:` what happened to the remote branch and to the local branch, with the reason for each one that was kept, and its `Undo:` section SHALL list the `restore` commands. The report of a run that keeps its branch SHALL say so under `Done:`. When the printed line of `delete-branch` carries `result_file`, the report SHALL take the branch line and the `restore` commands from that line. When `delete-branch` ended with a usage error, or Phase 5c.4 could not read the result record, the report SHALL say that the branch was not handled, and why. A remote branch recorded as `unknown` SHALL be reported as one whose deletion could not be confirmed, with the reason. When the pull request merged, `/idd-close` stopped and `delete-branch` deleted the local branch, the `Next:` line SHALL follow `now_on` and `default_updated`: when the clone is on the default branch and `default_updated` is `true`, it says so and that `/idd-close` reads the squash commit there; otherwise it first gives the commands that check out the default branch and bring it up to `origin/<default>`, and says that a local default branch that has diverged from `origin` needs a person first. In both cases it says that the run's commits are at the pull request's head commit.

#### Scenario: Both branches are deleted after a merge

- **GIVEN** a run whose close stage merged pull request 9 from the branch `idd/7-x`
- **AND** the remote branch and the local branch are both at the pull request's head commit, and the clone is on `idd/7-x`
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** the remote branch and the local branch are gone, the clone is on the default branch, the result record still has status `merged`, and `branch_cleanup` records `deleted` for both

#### Scenario: A branch that moved is kept

- **GIVEN** a merged run whose remote branch received one more commit after the merge
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** the remote branch is kept with a reason that names the two commits, the local branch is deleted, and the exit code is 0

#### Scenario: A commit pushed right before the deletion

- **GIVEN** a merged run whose remote branch receives a commit after `delete-branch` read its tip
- **WHEN** the deletion is sent
- **THEN** GitHub refuses it, the remote branch is kept with the late commit, and the reason names the commit the tip moved to

#### Scenario: A deletion that fails leaves the merge result as it was

- **GIVEN** a merged run on a remote that refuses to delete branches
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** `branch_cleanup.remote` is `kept` with git's message, the result record still has status `merged` with its merge commit, and the exit code is 0

#### Scenario: A repository with a workflow for deleted branches

- **GIVEN** a merged run in a repository whose default branch has a workflow with `on: delete`
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** the remote branch is kept with a reason that names the workflow, and the local branch is deleted

#### Scenario: A run that keeps its branch

- **GIVEN** a run started with `--keep-branch`
- **WHEN** its close stage merged the pull request and `close-stage.py delete-branch` runs
- **THEN** it prints `"status": "kept"`, exits 0, and both branches still exist

##### Example: delete-branch by the pull request and the two tips

The run's branch is `idd/7-x`, its pull request is 9, and the result record has status `merged`. In every row the exit code is 0 and the result record keeps status `merged`.

| Pull request as GitHub reports it | Remote branch | Local branch | `remote` | `local` |
| --- | --- | --- | --- | --- |
| `MERGED`, head branch `idd/7-x`, head commit the verified commit | at the head commit | at the head commit, checked out in the clone | `deleted` | `deleted`, the clone is on the default branch |
| the same | does not exist | at the head commit | `absent` | `deleted` |
| the same | at the head commit | does not exist | `deleted` | `absent` |
| the same | one commit after the head commit | at the head commit | `kept` | `deleted` |
| the same | at the head commit | one commit after the head commit | `deleted` | `kept` |
| the same | at the head commit | checked out in a second worktree | `deleted` | `kept` |
| the same | at the head commit, and the remote refuses the deletion | at the head commit | `kept` | `deleted` |
| the same | at the head commit; `git push origin --delete` deletes it and then exits non-zero | at the head commit | `deleted`, and `restore` has the push | `deleted` |
| the same | at the head commit; `git push origin --delete` exits non-zero and the remote cannot be read afterwards | at the head commit | `unknown`, and `restore` has the push | `deleted` |
| the same | at the head commit, and a commit is pushed to it while the open pull requests are listed | at the head commit | `kept`, and the reason names the new commit | `deleted` |
| the same | at the head commit, and the clone's `origin` names another repository | at the head commit, checked out in the clone | `kept` | `kept`, the clone stays on `idd/7-x`, and git is not asked to fetch |
| the same | at the head commit, and the clone's `origin` is `https://user:SECRET@example.test/o/r.git` or `ftp://user:SECRET@example.test/o/r.git`, or `https://user:p@SECRET@example.test/o/r.git` (a password that holds an `@`), or `SECRET@example.test:o/r.git` | at the head commit | `kept`, and the reason does not hold `SECRET` | `kept` |
| the same | cannot be read | at the head commit | `kept` | `deleted` |
| the same | at the head commit | at the head commit, checked out in the clone, and the local default branch has a commit `origin` lacks while `origin`'s default branch has the squash commit (the two have diverged) | `deleted` | `deleted`, and `default_updated` is `false` |
| the same | at the head commit | at the head commit, checked out in the clone, and the local default branch holds `origin/<default>` and one commit more | `deleted` | `deleted`, and `default_updated` is `true` |
| the same | at the head commit | checked out in the clone, and a `post-checkout` hook exits 1 | `deleted` | `kept`, and `now_on` is the default branch |
| the same | at the head commit | at the head commit, checked out in the clone; after the checks and before the deletion it becomes a symbolic ref to a branch `keep` at the head commit | `deleted` | `deleted`, and `keep` still exists |
| the same | at the head commit | checked out in the clone, with a local change the checkout of the default branch would overwrite | `deleted` | `kept`, the clone stays on `idd/7-x` |
| the same | at the head commit | checked out in the clone, and the working tree has an ignored file `local.cfg` at a path the local default branch tracks | `deleted` | `kept`, the clone stays on `idd/7-x`, and `local.cfg` is unchanged |
| the same | at the head commit | checked out in the clone, and the default branch on `origin` tracks `gen/out.txt` where the working tree has an ignored file | `deleted` | `deleted`, `default_updated` is `false`, and `gen/out.txt` is unchanged |
| the same | at the head commit | a symbolic ref `idd/7-x` that points to a branch `keep` at the head commit | `deleted` | `kept`, and `keep` still exists |
| the same | at the head commit | at the head commit, and the clone is on no branch (a detached HEAD) | `deleted` | `deleted`, and `now_on` is `HEAD` |
| the same | at the head commit | at the head commit, checked out in the clone, and git cannot say which branch the clone is on after the deletion | `deleted` | `deleted`, and `now_on` is `unknown` |
| the same | at the head commit, and pull request 10 is open with `idd/7-x` as its head branch | at the head commit | `kept`, and the reason names pull request 10 | `deleted` |
| the same | at the head commit, and pull request 11 is open with `idd/7-x` as its base branch | at the head commit | `kept`, and the reason names pull request 11 | `deleted` |
| the same | at the head commit, and pull request 12, from a fork, is open with `idd/7-x` as its base branch | at the head commit | `kept`, and the reason names pull request 12 | `deleted` |
| the same | at the head commit, and pull request 10 is open with `idd/7-x` as its head branch while the pull requests based on it cannot be listed | at the head commit | `kept`, and the reason names pull request 10 | `deleted` |
| the same | at the head commit, and the list of open pull requests with `idd/7-x` as their head branch holds as many entries from forks as were asked for | at the head commit | `kept`, and the reason says that the list stopped at that number | `deleted` |
| the same | at the head commit, and the open pull requests cannot be listed | at the head commit | `kept` | `deleted` |
| the same | at the head commit, and a pull request from a fork is open whose head branch is also named `idd/7-x` | at the head commit | `deleted` | `deleted` |
| `OPEN` | at the head commit | at the head commit | `kept` | `kept` |
| `CLOSED` | at the head commit | at the head commit | `kept` | `kept` |
| `MERGED`, head branch `other` | at the head commit | at the head commit | `kept` | `kept` |
| `MERGED`, head commit another commit | at the head commit | at the head commit | `kept` | `kept` |
| `MERGED`, from a fork | at the head commit | at the head commit | `kept` | `kept` |
| cannot be read | at the head commit | at the head commit | `kept` | `kept` |

##### Example: delete-branch when something else is going on

Every row is a merged run that keeps nothing by configuration; the two columns are what `branch_cleanup` records.

| What is going on | `remote` | `local` |
| --- | --- | --- |
| a commit is pushed between the last look and the deletion | `kept` | `deleted` |
| the default branch has a workflow with `delete:` below `on:` | `kept` | `deleted` |
| … with `on: [push, delete]` | `kept` | `deleted` |
| … whose events cannot be read (`on: {delete: {}}`) | `kept` | `deleted` |
| … with `on: push` | `deleted` | `deleted` |
| another worktree is in the middle of a rebase of the branch | `deleted` | `kept` |
| the rebase folder of a worktree cannot be looked into | `deleted` | `kept` |
| git cannot read the local branch | `deleted` | `kept` |
| the branch's section of the git config cannot be removed | `deleted` | `deleted`, with `config_section` |
| the clone's refspec leaves the default branch out | `deleted` | `deleted`, `default_updated` is true |

##### Example: delete-branch with nothing to act on

In every row no branch is deleted, git is not asked to push or to check out a branch, and the clone stays on `idd/7-x`.

| State before `delete-branch` runs | `status` printed | Exit |
| --- | --- | --- |
| no result record | `skipped` | 3 |
| a result record with status `stopped` | `skipped` | 3 |
| a result record with status `pushed` | `skipped` | 3 |
| status `merged`, and the run-state record is gone | `skipped` | 3 |
| status `merged`, and the run-state record has no `merged_branch` field | `skipped` | 3 |
| status `merged`, and the run-state record holds `merged_branch` `later` | `skipped`, and the reason names `later` | 3 |
| status `merged`, and the result record has no `run_id` | `skipped` | 3 |
| status `merged`, and the result record's `run_id` is not the run-state record's | `skipped` | 3 |
| status `merged`, and the run-state record names the default branch as the run's branch | `skipped` | 3 |
| status `merged`, and the run-state record names `--upload-pack=x` as the run's branch | `skipped` | 3 |
| status `merged`, and the run-state record names `--x` as the default branch | `skipped` | 3 |
| status `merged`, and the run-state record names `main.lock` as the default branch | `skipped` | 3 |
| status `merged`, and the run-state record names `idd/7-x.lock` as the run's branch | `skipped` | 3 |
| a result record of brackets nested 100000 deep, whose loading raises an error `delete-branch` has no case for | `skipped`, and the reason names the error | 3 |
| status `merged`, and the result record has no pull request number | `skipped` | 3 |
| status `merged`, and the result record has no verified commit | `skipped` | 3 |
| status `merged`, and the run-state record names issue 8 | `skipped` | 3 |
| status `merged`, and the path in the run-state record is `direct-commit` | `skipped` | 3 |
| status `merged`, and the run-state record holds `merged_branch` `keep` | `kept` | 0 |

##### Example: init records whether the run keeps its branch

| `init` is given | Result |
| --- | --- |
| every value, with `--merged-branch delete` | exit 0, the run-state record has `merged_branch` `delete` |
| every value, with `--merged-branch keep` | exit 0, the run-state record has `merged_branch` `keep` |
| every other value, without `--merged-branch` | usage error, exit 64, no run-state record |
| every value, with `--merged-branch later` | usage error, exit 64, no run-state record |

##### Example: keep or delete by flag and config

Under bash and under zsh, Step 0.2 of `/idd-all` resolves the value it passes to `init`:

| Arguments | `merged_branch` in the config | Value |
| --- | --- | --- |
| `#5` | no config, or no such field | `delete` |
| `#5` | `"delete"` | `delete` |
| `#5` | `"keep"` | `keep` |
| `#5` | `"Keep"`, `"no"`, `false`, `0` or an object | `keep`, with a warning that names the value |
| `#5` | the config file is empty, holds only whitespace, holds two JSON objects of which the first has `"delete"`, or is not JSON | `keep`, with a warning |
| `#5 --keep-branch` | no such field | `keep` |
| `#5 --keep-branch` | `"delete"` | `keep` |
| `--keep-branch #5 --review` | no such field | `keep`, and the run carries `--review` |
| `#5 --keep-branches`, `#5 --keep-branch=yes` or `#5 --keep` | any | the block, run with no `abort` function defined before it, stops with exit status 64 and a message that names `--keep-branch` |

##### Example: restoring a deleted branch

- **GIVEN** the first row of the Example "delete-branch by the pull request and the two tips", on a remote that has `refs/pull/9/head` at the head commit
- **WHEN** the commands of `branch_cleanup.restore` are run in the clone, in order
- **THEN** the local branch `idd/7-x` and the remote branch `idd/7-x` exist again at the head commit

##### Example: restoring the remote branch after the local branch moved

- **GIVEN** the row of the Example "delete-branch by the pull request and the two tips" in which the local branch is one commit after the head commit, so that the remote branch was deleted and the local branch was kept
- **WHEN** the commands of `branch_cleanup.restore` are run in the clone, in order
- **THEN** `restore` is the one command `git push origin <head commit>:refs/heads/idd/7-x`, the remote branch `idd/7-x` exists again at the head commit, and the local branch is still at its later commit

##### Example: a second delete-branch call

`delete-branch` runs twice for the same merged run. In every row both calls exit 0.

| After the first call | Changed before the second call | The second call records |
| --- | --- | --- |
| `remote` `deleted`, `local` `deleted` | nothing | `deleted` and `deleted`, the same `restore` as the first call, and git is not asked to push |
| `remote` `kept` (the remote refused the deletion), `local` `deleted` | the remote accepts deletions | `deleted` and `deleted`, and `restore` has the fetch and the push |
| `remote` `kept` (the remote refused the deletion), `local` `deleted` | the pull request cannot be read | `kept` with the reason and `deleted`, and `restore` has the fetch |
| `remote` `deleted`, `local` `deleted` | a local branch `idd/7-x` is created again at the head commit | `deleted` and `deleted`, and the new local branch still exists |
| `remote` `deleted`, `local` `deleted` | the recorded `branch_cleanup` is changed to name another commit | `absent` and `absent` |
| `remote` `deleted`, `local` `absent` (the clone had no such branch) | a local branch `idd/7-x` is created at the head commit | `deleted` and `deleted`, and the new local branch is gone: the first call had deleted no local branch |
| `remote` `deleting` (the first call ended after recording it), and the remote branch is gone | nothing | `remote` `deleted`, and `restore` has the push |
| `local` `deleting` (the first call ended after recording it), and the local branch is still at the head commit | nothing | `local` `deleted`, and the local branch is gone |
| `remote` `unknown` (the first call's push exited non-zero and the remote could not be read), and the remote branch is gone | nothing | `remote` `deleted`, and `restore` has the push |
| `remote` `deleting` (the first call ended after recording it) | the remote cannot be read | `remote` `unknown` with the reason, and `restore` has the push |
| `remote` `deleting` (the first call ended after recording it), and the remote branch is gone | the pull request cannot be read | `remote` `unknown` with the reason, `local` `kept`, and `restore` has the push |

##### Example: the result record changes while the branches are handled

- **GIVEN** the first row of the Example "delete-branch by the pull request and the two tips"
- **AND** the result record is replaced by one with status `stopped` after the local branch was deleted and before `delete-branch` writes its outcome
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** it exits 0; the printed line has status `done`, `deleted` for both branches, the two `restore` commands, and `result_file`; and the result record is the replaced one, without `branch_cleanup`
- **AND** the same holds when the record is replaced by one nested so deep that it cannot be read back

##### Example: Phase 5c.4 calls delete-branch only for a merged result

The block of Phase 5c.4 in `skills/idd-all/SKILL.md` (between the lines `# >>> delete-branch` and `# <<< delete-branch`), run under bash and under zsh with a `close-stage.py` that only records how it was called:

| Result record | Issue number | `delete-branch` is called | The block prints |
| --- | --- | --- | --- |
| status `merged` | `7` | once, with `--cwd`, `--repo` and `--issue 7` | the exit code of `delete-branch` |
| status `pushed` | `7` | not called | that the run merged no pull request, with the status |
| status `stopped` | `7` | not called | that the run merged no pull request, with the status |
| an object without `status` | `7` | not called | that the run merged no pull request |
| no file | `7` | not called | that no result record could be read |
| a file that is not JSON | `7` | not called | that no result record could be read |
| an empty file | `7` | not called | that no result record could be read |
| `{"status": "merged"}` followed by text that is not JSON | `7` | not called | that no result record could be read |
| status `merged` | `7x` | not called | that the issue number is not numeric |

##### Example: Phase 5c runs delete-branch after the close attempt

- **GIVEN** `skills/idd-all/SKILL.md`
- **WHEN** its Phase 5c and Phase 6 are read
- **THEN** the block that runs `close-stage.py" delete-branch` comes after the block that runs `close-stage.py" confirm-close`; the text states that it runs when the result status is `merged`, whether or not the close finished; Step 0.7 passes `--merged-branch` to `init`; and the Phase 6 report template has a `Done:` line and an `Undo:` line for the branch

### Requirement: The spec preflight is asked before anything is made

`idd-all` SHALL run `scripts/spec-preflight-early.sh` after it printed the path and before it writes the unattended marker, takes the tree lock, or makes a branch. The helper SHALL ask `spec-change.py preflight`, the one `idd-implement` asks, and write nothing. Rest mode SHALL ask before the run starts, where every answer is one line and none stops the run, because the queue can hold issues that need no spec, and again for each issue it hands out, where a stop is the stop of that issue; a batch of named issues SHALL ask once, with every issue. A run with `--in-chain` SHALL NOT ask: the run of the root did.

The helper SHALL stop (exit 3) only on an answer that is certain to stop code work later: `init-openspec` while `spec-change.py` has no `init` subcommand, `linked-worktree`, or `install-spectra` in an unattended run or when npm cannot install it. `init-openspec` with such a subcommand SHALL go on (the run makes the directory on the branch of the issue), and so SHALL `declined` (the configuration says the repository writes no spec). It SHALL go on (exit 0, with one line) in every other case, among them an answer or a permission that could not be read, and SHALL go on when one of the issues is a meeting, which writes no spec. An issue is a meeting when its latest trusted Diagnosis says so or, when it has none, when its own text gives the type meeting. A missing argument is exit 2 and SHALL NOT read as go on.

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

### Requirement: A run that never merges stops when no Blocking finding is left

For a run with `--review` and without a stop mode, `next` SHALL answer `stop` with `merge: false` when the newest verify round is `not_clean` with 0 Blocking findings, whatever the round number, and SHALL record no fix answer. The reason SHALL say that such a run fixes Blocking findings only. The `to_fix` count of every round of such a run SHALL be its Blocking count. A round whose report could not be read SHALL keep the rounds that are left.

#### Scenario: A review run with in-scope findings only

- **GIVEN** a `--review` run without a stop mode whose first round has 0 Blocking and 17 In-scope fix findings
- **WHEN** `next` is asked
- **THEN** it answers stop without a merge, and no further round runs

##### Example: next for a run that never merges, without a stop mode

| Newest round | Gate status | `decision` | `to_fix` |
| --- | --- | --- | --- |
| 0 Blocking, 17 In-scope fix | not_clean | stop | 0 |
| 2 Blocking, 3 In-scope fix | not_clean | fix | 2 |
| round 1, no readable report | unparseable | fix | — |

### Requirement: The close stage can run again on the same commit

At the end of a run Phase 6 SHALL keep the run-state record and the result of a run that names its issue, does not carry `--review`, and merged or pushed nothing; it SHALL remove them otherwise (those of an issue of a chain go with the records of its root), and the next `/idd-all` of the issue SHALL remove them when it starts. While the record is not too old, `close-stage.py run` SHALL be able to run again on it: every check SHALL be made again, the verify report of the run still counts, and no new verify round is needed while the head of the branch is the reviewed commit.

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

### Requirement: The branch name of an issue is made and judged in one place

The branch name of an issue SHALL be made by `scripts/lib/branchname.py` from the number and the title, and by nothing else: `idd/<N>-<slug>`, where the slug is the title in lower case with every run of characters other than ASCII letters and digits turned into one `-`, at most 40 characters, without a `-` at either end; and `idd/<N>`, without a `-`, when nothing of the title is left. The branch setup of `idd-all`, `idd-implement`, the branch naming of `references/pr-flow.md`, and the slugs of `idd-worktree.sh` SHALL use it. A blank title is one that was lost on the way, since GitHub has no issue without a title: no name SHALL be made from it, and the caller SHALL stop before a branch is made. `idd-worktree.sh` works without a title too (gh is not available, for example) and then uses the bare form; a blank title is no title there, and a blank `--slug` stops it (capability `idd-worktree-isolation`).

The same module SHALL say whether a name is a branch of issue `N` that may be pushed: `idd/<N>`, or `idd/<N>-` followed by ASCII letters, digits, `.`, `_` and `-`, without `..` and not ending in `.` or `.lock`. `close-stage.py` asks it (capability `idd-all-rest`). Every step that looks for the branch of an issue by its name SHALL read `idd/<N>` as well as `idd/<N>-…`.

Before this requirement a title without a slug gave the branch `idd/<N>-`. The program SHALL NOT make that name any more, and the name SHALL still count as a branch of the issue, so that a run that is on it reaches its push without a branch or a run state being renamed.

`idd-all`, when the existing-work check named no branch, and `idd-implement` run directly SHALL ask `branchname.py pick` which branch the run works on, so that both judge alike. For a title with a slug it is the name made from it, and git is not asked. For a title without one, `pick` SHALL first ask origin for its default branch, `idd/<N>` and `idd/<N>-` and fetch those that are there; a branch has commits of its own when it, in the clone or on origin, has a commit that origin's default branch does not have; and the answer has only these three forms:

- `idd/<N>-` has none: `idd/<N>`.
- `idd/<N>-` has some, and `idd/<N>` does not exist or has none: `idd/<N>-`.
- Both have some: none. `pick` SHALL exit 3, name both, and change no branch; which one is gone on with is for a person to say. The same exit is given when git or origin does not answer.

`idd-all` SHALL then go on as for any name that is taken (`scripts/take-branch.sh`). `idd-implement` SHALL make no branch of a name that is taken, in the clone or, for a title without a slug, on origin: it stops there and asks. It SHALL read the default branch itself, in the block that makes the branch, and stop when it cannot. When a new branch is made beside a taken `idd/<N>-`, its name SHALL be `idd/<N>-2`, `idd/<N>-3`, ….

#### Scenario: a title in Chinese gives a branch that can be pushed

- **WHEN** an unattended PR-mode `/idd-all #19` starts on an issue whose title has no ASCII letter or digit
- **THEN** the run works on the branch `idd/19`, and no branch `idd/19-` is made

##### Example: the branch name of a title

| title of #19 | branch |
| --- | --- |
| `修正匯出時的錯誤` | `idd/19` |
| `修正 PDF 匯出` | `idd/19-pdf` |
| `--- !! ---` | `idd/19` |
| `ＡＢＣ１２３` (full-width) | `idd/19` |
| `Café 錯誤` | `idd/19-caf` |
| `bug: type meeting issue idd-all idd-plan never runs` (the 40th character is a separator) | `idd/19-bug-type-meeting-issue-idd-all-idd-plan` |
| blank: it was not read | none; the step stops and makes no branch |

#### Scenario: a run that began under the old name goes on

- **GIVEN** a clone with a local branch `idd/19-` that an earlier version made, with a commit that was not pushed
- **WHEN** `/idd-all #19` runs there again
- **THEN** the run goes on with that branch and its commit

##### Example: the branch of an earlier version

The title of #19 is `修正匯出時的錯誤`.

| in the clone | the run works on |
| --- | --- |
| `idd/19-` with a commit, named by the existing-work check | `idd/19-`, with the commit |
| the same, and the answer of the check was lost | `idd/19-`, with the commit |
| the same, and the folder is on that branch | `idd/19-`, with the commit |
| `idd/19-` without a commit of its own | `idd/19`, from origin's default branch |
| nothing; `idd/19-` with a commit of #19 that never landed is on origin | `idd/19-`, with the commit |
| `idd/19-` with a commit, here or only on origin, and an `idd/19` without one (`idd-worktree.sh` made it) | `idd/19-`, with the commit |
| `idd/19-`, whose commit landed on origin's default branch after the clone last fetched | `idd/19`, from origin's default branch as it is now |
| nothing; `idd/19-` was deleted on origin, and the clone still has its tracking ref | `idd/19`, from origin's default branch |
| `idd/19-` and `idd/19`, each with a commit of its own | none: the run stops, names both, and both stay as they are |
| the same, and the existing-work check named `idd/19` | `idd/19`, with the commit |

### Requirement: A stop in a linked worktree says how to go on

When `scripts/spec-preflight-early.sh` stops on `linked-worktree` (exit 3), it SHALL print, after its `→ Spec preflight:` line, lines that begin with `→` and say:

1. the command that makes a standalone clone, ready to run: `python3 <path of idd-clone.py> create <N> --repo-root <the worktree>`, every path quoted for the shell where it needs it. `<N>` is the lowest of the issue numbers it was given, because one clone serves the whole call;
2. where that clone goes, and how to put it elsewhere: `--dir`, with a place inside the worktree as the example, and that such a clone goes with the worktree. When the issue has a clone already, the line SHALL name it and say that the command prints that one again; when its recorded clone is not there now, it SHALL say so. No other place is offered then;
3. how to run again: the same command, with the flags that were used and `--cwd <the folder the command prints>`.

Without an issue number (a run from scratch) the command SHALL carry `<N>` and a line before it SHALL say to file the issue first. Where no main working tree can be found, one line SHALL say so, and no command SHALL be printed.

The helper SHALL NOT make the clone, and neither SHALL an unattended run of `idd-all`: the usual place is in the main folder, and a run cannot see that it was told not to write there. `idd-all` SHALL pass all the lines on. No other stop, and no answer that goes on, prints these lines.

#### Scenario: An agent starts the run in its own worktree

- **GIVEN** an account that can write, a repository that keeps specs, and a linked worktree of it
- **WHEN** an unattended `/idd-all #5` starts in the worktree
- **THEN** it stops before anything is made and prints the command, the place and the way to run again
- **AND** the printed command makes a clone whose settings are the main folder's, and a run with `--cwd <that clone>` gets past the spec preflight

##### Example: what the stop in a linked worktree prints

| started in | issues | mode | lines after the first | the command names |
| --- | --- | --- | --- | --- |
| a linked worktree | 12 and 5 | unattended or attended | 3 | 5 |
| a linked worktree, and #5 has a clone | 5 | unattended | 3, the second names that clone | 5 |
| a linked worktree, and the recorded clone of #5 is not there now | 5 | unattended | 3, the second says so | 5 |
| a linked worktree | none | unattended | 4, the first says to file the issue | `<N>` |
| a linked worktree of a bare repository | 5 | unattended | 1 | no command |
| a linked worktree | none | rest mode, before its queue | 0, it goes on | no command |
| a folder without a spec directory that nothing can make | 5 | unattended | 0 | no command |

### Requirement: The start-up probe names the model of the cross-model seat

The probe that `close-stage.py init --codex-call` makes SHALL name the model that the cross-model seat is to run with, resolved for the directory given with `--cwd` by the function that `verify-round.py codex-profile` and `verify-round.py probe` use (`idd-verify`, requirement "Codex channel is fully dependency-resolved"). When no model can be resolved, `init` SHALL make the probe without one and SHALL write the run state all the same, and the line it prints SHALL say why there was no model. When it named a model and cannot tell, the line SHALL name that model and its layer. What the line says when the quota is used up SHALL end with the reset time, or with the words that there is none. Without `--codex-call` nothing is resolved. A sub-run of a chain (`--in-chain`) makes no probe of its own: the one its root made holds for it (capability `idd-all-chain`).

#### Scenario: A codex-call without a model of its own

- **GIVEN** a `codex-call` that refuses a call without `--model` before it sends anything, and a quota that is used up
- **WHEN** a run starts
- **THEN** `init` names the model of codex-pro, says that the quota is used up, and writes `cross_model_quota` true into the run state

##### Example: what the start-up probe names

The quota is used up in every row. In the last one the `codex-call` answers a model that Codex does not know before it comes to the quota.

| `codex-call` | codex-pro | Named | `cross_model_quota` | The line |
| --- | --- | --- | --- | --- |
| requires `--model` | installed | the model of `defaults.json` | true | the quota is used up |
| has a model of its own | installed | the model of `defaults.json` | true | the quota is used up |
| requires `--model` | not installed | none | false | no model could be resolved, and why; cannot tell |
| has a model of its own | not installed | none | true | no model could be resolved, and why; the quota is used up |
| requires `--model` | installed, with a profile in the project | the model of the profile | true | the quota is used up |
| requires `--model` | installed, and the profile of the project says `--output` | none | false | no model could be resolved, and why; cannot tell |
| gets a refusal of the model | installed | the model of `defaults.json` | false | that model and `defaults.json`; cannot tell |
