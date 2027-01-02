# idd-pr-hitl-modes Specification

## Purpose

Defines how an IDD orchestrator skill (`idd-all`, `idd-all-chain`) resolves two run-shape axes — **path** (PR vs direct-commit) and **interaction** (attended / human-in-the-loop vs unattended) — from a single source of truth (`pr_policy` config plus the `--pr` / `--no-pr` / `--in-chain` flags), so the two axes never split into duplicate config surfaces. Each resolved `(path, interaction)` tuple shapes whether a run opens a PR and whether sub-skills may ask the user questions. Consumed by `idd-all` (v2.40.0+) and `idd-all-chain` (v2.55.0+).

## Requirements

### Requirement: Mode resolution from pr_policy and flags

`idd-all` SHALL resolve a `(path, interaction)` tuple at Phase 0.5 from the existing `pr_policy` config field, `--pr` / `--no-pr` per-invocation flags, and the new `--in-chain` per-invocation flag introduced in v2.55.0+. The two axes MUST derive from a single source of truth — either `pr_policy` or `--in-chain` — to prevent duplicate config surfaces.

Resolution precedence (first match wins):

1. `--in-chain` flag → `(direct-commit, unattended)` — chain context tuple introduced for `/idd-all-chain` recursive invocations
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

When tuple is `(direct-commit, unattended)` resolved from `--in-chain`, `idd-all` Phase 0.5 MUST skip PR-mode branch creation (no `git checkout -b idd/<N>-<slug>`) and remain on the current branch (assumed to be a cluster branch managed by the calling `/idd-all-chain` shell). Phase 5.5 PR creation MUST be skipped entirely (the cluster PR is opened by `/idd-all-chain` Phase 3 after the chain queue completes).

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


<!-- @trace
source: idd-583-rest-direct-commit
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/references/parallel-orchestration.md
  - plugins/issue-driven-dev/CLAUDE.md
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/references/batch-and-cluster.md
  - plugins/issue-driven-dev/references/pr-flow.md
  - docs/commands.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/scripts/lib/reststate.py
  - docs/workflows.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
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

---
### Requirement: Direct-commit path stays on current branch and skips PR

When the resolved path is `direct-commit`, `idd-all` SHALL NOT create a feature branch and SHALL NOT create a PR. Commits land on whichever branch the user currently has checked out. `idd-all` SHALL NOT push during Phases 1 to 4. After a clean verify, `idd-all` SHALL push only when the current branch is the default branch, and only so that the fix exists on the remote default branch before the issue is closed; on any other branch it SHALL stop at verified without pushing. Before the push it SHALL require that every outgoing commit (`origin/<default>..HEAD`) references the issue as `#<N>`, so commits that are not this run's are never pushed, that `HEAD` is the head of the range named by the verify report and is still `HEAD` and on the default branch right before the push, that the push names that verified commit rather than re-resolving `HEAD`, and that no outgoing commit's subject or body carries a `close`, `fix`, or `resolve` keyword before an issue reference (`#<digits>`, `owner/repo#<digits>`, or an issue or pull-request URL, a preceding hyphen or slash included), because GitHub would close the issue from such a commit without `/idd-close`. It SHALL also run the local CI gate (`idd-ci-gate.sh run --commit <verified commit>`, capability `local-ci-gate`) and push only when the gate exits 0 or 10; with exit 10 (remote mode) there is no remote result for commits that were never pushed, so the push proceeds and remote CI runs after it. Any failed condition SHALL stop at verified without pushing.

#### Scenario: direct-commit on default branch

- **GIVEN** resolved path is `direct-commit`
- **AND** user is on the default branch
- **WHEN** `idd-all` runs Phases 1–4
- **THEN** commits land on the default branch, no `idd/<N>-<slug>` branch is created, and nothing is pushed before verify completes

#### Scenario: direct-commit respects pre-existing feature branch

- **GIVEN** resolved path is `direct-commit`
- **AND** user is already on a feature branch named `wip/foo`
- **WHEN** `idd-all` runs
- **THEN** commits land on `wip/foo` without checking out any new branch

#### Scenario: direct-commit skips PR creation

- **GIVEN** resolved path is `direct-commit`
- **WHEN** Phase 5 begins
- **THEN** Phase 5 logs `→ direct-commit path: skipping PR` and does not invoke `gh pr create`

#### Scenario: clean verify on the default branch pushes, then closes

- **GIVEN** resolved path is `direct-commit` on the default branch
- **AND** the verify gate reports `clean`
- **WHEN** the close stage runs
- **THEN** `idd-all` pushes the verified commit itself (`git push origin <sha>:refs/heads/<default>`), confirms on GitHub that the default branch now points at it, and only then invokes `/idd-close #<N>` with the orchestrated directive

The local CI gate can run for as long as its own time limit (`ci.timeout_seconds`, one hour by default). After it ends and before the push, the close stage SHALL read again, in the same process, the verify gate for the commit it is about to push and whether anyone else became involved after the run started, and SHALL NOT push when either check stops.

##### Example: what the direct path reads again after the local CI gate

| While the local CI gate runs | Local CI gate | Result |
| --- | --- | --- |
| nothing changes on the issue | pass | `pushed` |
| a teammate comments on the issue | pass | `stopped`: the comment came after the run started; nothing is pushed |
| a new verify report for the same commit says FAIL | pass | `stopped`: the verify gate; nothing is pushed |

#### Scenario: local CI fails before a direct-commit push

- **GIVEN** resolved path is `direct-commit` on the default branch and the verify gate reports `clean`
- **AND** the local CI gate exits 1 for the verified commit
- **WHEN** the close stage runs
- **THEN** `idd-all` does not push and does not close, and the run report contains `Stopped:` naming the CI guardrail

#### Scenario: clean verify on a feature branch stops at verified

- **GIVEN** resolved path is `direct-commit` on `wip/foo`
- **AND** the verify gate reports `clean`
- **WHEN** the close stage runs
- **THEN** `idd-all` does not push and does not close, and the run report contains `Stopped:` stating that the fix is not on the default branch

---
### Requirement: Attended interaction permits sub-skill questions

When the resolved interaction is `attended`, `idd-all` SHALL NOT inject any `UNATTENDED MODE` directive into sub-skill invocation args. Each sub-skill's own attended-by-default behavior — `/idd-plan`'s `EnterPlanMode` approval, `spectra-discuss` multi-turn pacing, `spectra-propose` Step 10 Park/Apply prompt, `idd-implement` `AskUserQuestion` checkpoints — MUST take effect natively. The one exception is `/idd-close` invoked by the close stage: it carries the `ORCHESTRATED BY /idd-all` directive in both interactions, so its stop points take the defaults that requirement "idd-close honors the orchestrated directive from idd-all" lists instead of asking; only its distribution-sync question is still asked when the interaction is attended.

> The Plan-tier gate lives in `/idd-plan`, not in `idd-implement` (`#292`). Which phase invokes which skill is stated once, in `skills/idd-all/SKILL.md`'s dispatch table; this spec constrains the *directive injection* and defers to that table for routing.

#### Scenario: attended mode allows EnterPlanMode

- **GIVEN** resolved interaction is `attended`
- **AND** Phase 2 diagnose returns Complexity = `Plan`
- **WHEN** Phase 3p invokes `/idd-plan` (per the dispatch table in `skills/idd-all/SKILL.md`)
- **THEN** the args string contains no `UNATTENDED MODE` directive
- **AND** `/idd-plan` triggers `EnterPlanMode` for user approval, then chains to `idd-implement`

#### Scenario: attended mode allows spectra-discuss multi-turn

- **GIVEN** resolved interaction is `attended`
- **AND** Phase 2 diagnose returns Complexity = `Spectra`
- **WHEN** Phase 3b invokes `spectra-discuss`
- **THEN** the args string contains no `UNATTENDED MODE` directive
- **AND** `spectra-discuss` paces the discussion across multiple turns using `AskUserQuestion` per its native default

#### Scenario: attended close stage applies idd-close's defaults

- **GIVEN** resolved interaction is `attended` and the verify gate reports `clean`
- **WHEN** the close stage invokes `/idd-close`
- **THEN** the args carry the `ORCHESTRATED BY /idd-all` directive and no `UNATTENDED MODE` directive
- **AND** `/idd-close` does not ask at Step 1.55, 1.6, 3.5, 3.6 or 6.3, and asks at Step 6.5 when it detects a distribution

---
### Requirement: No silent timeout on sub-skill questions

`idd-all` SHALL NOT impose any silent timeout on sub-skill `AskUserQuestion` or `EnterPlanMode` prompts when running in attended interaction mode. The skill documentation MUST state explicitly that attended mode assumes a user is in session.

#### Scenario: attended mode honors indefinite wait

- **GIVEN** resolved interaction is `attended`
- **AND** a sub-skill issues an `AskUserQuestion`
- **WHEN** the user does not respond for 30 minutes
- **THEN** `idd-all` does not abort, kill, or auto-answer the prompt; the sub-skill remains paused awaiting user input


<!-- @trace
source: idd-all-hitl-mode
updated: 2026-05-04
code:
  - plugins/issue-driven-dev/references/usecase-routing.md
  - .agents/skills/spectra-debug/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-plan/SKILL.md
  - .claude-plugin/marketplace.json
  - plugins/issue-driven-dev/CLAUDE.md
  - plugins/issue-driven-dev/references/ic-r011-checkpoint.md
  - .agents/skills/spectra-ask/SKILL.md
  - AGENTS.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - .agents/skills/spectra-commit/SKILL.md
  - .agents/skills/spectra-discuss/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - .agents/skills/spectra-archive/SKILL.md
  - CLAUDE.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/pr-flow.md
  - .agents/skills/spectra-audit/SKILL.md
  - .agents/skills/spectra-apply/SKILL.md
  - .agents/skills/spectra-propose/SKILL.md
  - plugins/issue-driven-dev/.claude-plugin/plugin.json
  - .spectra.yaml
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - .agents/skills/spectra-ingest/SKILL.md
-->

---
### Requirement: Documentation reflects two-mode contract

The `idd-all` SKILL.md frontmatter `argument-hint` and `description` SHALL document the new mode matrix. `references/pr-flow.md` SHALL include an additive section stating that `idd-all` consumes `pr_policy` identically to `idd-implement`. The skill body SHALL include at least one usage trace per resolved tuple — a `(PR, unattended)` example and a `(direct-commit, attended)` example.

#### Scenario: argument-hint mentions --no-pr

- **WHEN** a user reads the `idd-all` SKILL.md frontmatter
- **THEN** the `argument-hint` field includes `--no-pr` and a one-line description of the HITL direct-commit mode it triggers

#### Scenario: pr-flow.md cross-references idd-all

- **WHEN** a maintainer reads `references/pr-flow.md`
- **THEN** the document contains a section titled `idd-all path resolution` (or equivalent) explicitly stating that `idd-all` resolves `pr_policy` per the same algorithm as `idd-implement`

<!-- @trace
source: idd-all-hitl-mode
updated: 2026-05-04
code:
  - plugins/issue-driven-dev/references/usecase-routing.md
  - .agents/skills/spectra-debug/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-plan/SKILL.md
  - .claude-plugin/marketplace.json
  - plugins/issue-driven-dev/CLAUDE.md
  - plugins/issue-driven-dev/references/ic-r011-checkpoint.md
  - .agents/skills/spectra-ask/SKILL.md
  - AGENTS.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - .agents/skills/spectra-commit/SKILL.md
  - .agents/skills/spectra-discuss/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - .agents/skills/spectra-archive/SKILL.md
  - CLAUDE.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/pr-flow.md
  - .agents/skills/spectra-audit/SKILL.md
  - .agents/skills/spectra-apply/SKILL.md
  - .agents/skills/spectra-propose/SKILL.md
  - plugins/issue-driven-dev/.claude-plugin/plugin.json
  - .spectra.yaml
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - .agents/skills/spectra-ingest/SKILL.md
-->

---
### Requirement: PR mode SHALL check for existing work before it creates a feature branch

In PR mode, `idd-all` SHALL run the existing-work check for each issue before Phase 0.5 creates the `idd/<N>-<slug>` feature branch. A blocked verdict SHALL leave the working tree and the branch list unchanged. Direct-commit mode SHALL run the same check at the same point in its flow, before it changes anything.

#### Scenario: Blocked issue in PR mode

- **GIVEN** `idd-all` runs in PR mode on an issue whose verdict is `blocked`
- **WHEN** the check completes
- **THEN** no feature branch SHALL have been created
- **AND** the working tree SHALL be as it was before the run

#### Scenario: Clear issue in PR mode

- **GIVEN** an issue whose verdict is `clear`
- **WHEN** the check completes
- **THEN** Phase 0.5 SHALL proceed as before

---
### Requirement: Clean verify leads to merge and close

After verify, `idd-all` SHALL ask the verify gate whether the latest verify round is clean. When the gate reports `clean` (for a run with a stop mode: when requirement "A configured stop mode decides when the fix loop stops and whether the run merges" allows the merge), the path is `PR`, and every merge guardrail passes, `idd-all` SHALL squash-merge the PR, fetch the remote default branch, and invoke `/idd-close #<N>` with the orchestrated directive, without asking the user first. When the path is `direct-commit`, the push-then-close behaviour of the requirement "Direct-commit path stays on current branch and skips PR" applies. `idd-all` SHALL NOT merge or close when the run carries `--review`, when it runs with `--in-chain`, or when the issue type is `meeting`. Every check that guards the merge or the push SHALL run in the same process as the merge or the push, and the run's flags SHALL be read from a run-state record written when the mode is resolved, not from shell state or the model's memory. Every value in that record SHALL be given explicitly when it is written (a lost value is an error, never a default that allows merging); a missing or foreign record, or one more than 24 hours old, SHALL stop the close stage. The age is measured from the last verify round the record holds, or from the record's creation when it holds none, so that a long run is not stopped by its own length. A run without a stop mode, which has two rounds at most, SHALL also stop when its record was created more than 7 days ago. The age SHALL be checked when the close stage starts and again right before the merge or the push. What happened after the run began is read from the record's creation, whatever its age. The close stage SHALL also stop when the run was downgraded from the PR path (a missing ralph-loop), when the issue's author or the last editor of its body lacks write access to the repository, when the fetch or push URL of the clone's `origin` is not `github.com/<repo>`, and when a workflow publishes on a push to the default branch. Publishing detection is a named limit (maintainer decision after verify round 7): it reads the workflow files for a list of known publishing steps and treats a trigger it cannot read as publishing, so a release path that is not on the list (a `make` target, `rsync`, a remote action, a script at the repository root) is not detected and the merge publishes. A repository whose merges publish in such a way SHALL be run with `--review`.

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


<!-- @trace
source: idd-576-age-before-landing
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/close-stage-rerun.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
-->

---
### Requirement: The close stage merges only runs whose intent was confirmed

The close stage SHALL merge, push or close only when the run's intent was confirmed. It SHALL read the issue and its comments as GitHub renders them (`body_html`), and SHALL stop at verified, with the PR left open, when any of these holds (a closed list): a comment on the issue was posted by an account without write access to the repository, bots excepted; the issue body shows an open clarity question, read wherever GitHub shows it and whatever heading stands above it (in a table with a `Status` header, a row whose Status cell starts with `surfaced` or `deferred`; in a table without one, a row with a cell that is exactly `surfaced` or `deferred`; outside any table, a line with pipes whose cell starts with one of the two words; and under a Clarity Surface heading, as the diagnosis gate reads it, a row whose Status is none of `surfaced`, `deferred`, `resolved`, `dismissed` and `passed`, an empty cell included, and every row of the first table there when it has no `Status` column); the Diagnosis that idd-all Phase 2 routes on (the newest trusted comment with a `## Diagnosis` line) has no readable Complexity tier; or any comment shows a record line `- **Reason**: <literal>` whose literal is `unattended-auto-Step-3.4-layerV-deferred` or `unattended-auto-Step-4-choice-default` and no Decision comment was posted after it. A Decision comment records what a person decided; it answers every record posted before it. The tier of the Diagnosis SHALL NOT stop the close stage: an unattended run that implemented a Plan, Spectra or SDD-warranted issue merges and closes like any other when every check passes (decision of 2026-11-10, comment 6761899504, which replaces that item of decision 6566557673). Proposed Corrections that an unattended run listed and nobody answered SHALL NOT stop the close stage either; the close stage SHALL count the comments that show a Proposed Corrections section with content after the latest Decision comment, put that count in its result as `proposed_corrections`, and the run report SHALL say how many there are and that they were not applied (decision of 2026-11-10, comment 6761657951). Foresay's traceable branch requires the intent to be clear and the action reversible; unattended runs skip intent confirmations on purpose and record that they did, and comments and attachments steer diagnose and implement. The Stage 1 strategy confirmation an unattended diagnose performs itself is attention, not a skipped confirmation, and is not on the list (decision of 2026-11-02, comment 6568180861). The threat model is an orchestrator that can be wrong, not one that deceives: these checks stop honest mistakes, and they cannot stop an orchestrator that deliberately mislabels a finding, omits a record or posts a Decision on its own.

#### Scenario: A comment by someone without write access

- **GIVEN** the verify gate reports `clean`
- **AND** one comment on the issue was posted by an account with read access only
- **WHEN** the close stage runs
- **THEN** `idd-all` neither merges nor closes, and the run report names the comment's author under `Stopped:`

#### Scenario: The tier does not decide the merge

- **GIVEN** the latest Diagnosis records a tier and every other check passes
- **WHEN** the close stage runs
- **THEN** the result is the one in the table below

##### Example: result by tier and interaction

| Tier in the latest Diagnosis | Interaction | Result |
| --- | --- | --- |
| `Simple` | unattended | merged |
| `Plan` | unattended | merged |
| `Spectra` | unattended | merged |
| `SDD-warranted` | unattended | merged |
| `Plan` | attended | merged |
| no readable tier | either | stopped |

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


<!-- @trace
source: idd-835-clarity-status-values
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/clarity-gate.py
  - plugins/issue-driven-dev/scripts/lib/intent.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/clarity.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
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

---
### Requirement: Unattended fix loop covers in-scope findings with a two-round limit

This requirement applies to a run without a stop mode; a run with one follows requirement "A configured stop mode decides when the fix loop stops and whether the run merges". When the resolved interaction is `unattended` and the verify gate reports `not_clean`, `idd-all` SHALL fix every Blocking finding, and every In-scope fix finding unless the run carries `--review` or `--in-chain` (those runs never merge and keep the Blocking-only scope), in the same branch and run verify again, for at most 2 verify rounds in total (one fix pass between them). The number of rounds already run SHALL be read from the run-state record, not from the model's memory; every new commit the verify gate judged, and every new report on the same commit, counts as one round, also when its report was missing or could not be read or the fix pass made no commit. The close stage SHALL stop, without merging, an unattended run without a stop mode whose record holds more than 2 rounds, or whose newest verify report is not in the record, an empty record included, or whose record holds fewer attempts than rounds. When the run-state record cannot be read, or `next` answers undecided (its printed answer carries `decided: false`) with nothing recorded yet (round 0), a run without a stop mode SHALL count its rounds itself, as before the record existed, and from that round on SHALL keep counting itself for the rest of the run, not taking `next`'s count again (next counts only the rounds it recorded); the run stops at its own limit. Such a run has a round that is not in the record, so the close stage does not merge it. An undecided answer at a later round (next could not record a fix answer) is a stop that Phase 4 takes as it is. If the gate still reports `not_clean` after the second verify round, `idd-all` SHALL stop at verified without merging or closing. When the resolved interaction is `attended`, `idd-all` SHALL NOT fix findings automatically; it SHALL hand the findings back to the user, and merge and close only follow a later round that the gate reports `clean`. When the gate reports `clean` with `low_in_scope` above zero, `idd-all` SHALL NOT change the branch for those findings (the commit that merges is the commit the round reviewed); it SHALL file them together as one follow-up issue before the close stage.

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


<!-- @trace
source: verify-stop-modes
updated: 2026-11-21
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

#### Scenario: An empty round record does not merge

- **GIVEN** a run without a stop mode whose round record is empty
- **AND** the newest verify report on the issue is clean
- **WHEN** the close stage runs
- **THEN** it stops without merging, and the reason says that Phase 4 never judged the report


<!-- @trace
source: idd-595-fix1
updated: 2026-11-22
code:
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/close-stage.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->


<!-- @trace
source: idd-595-fix4
updated: 2026-11-22
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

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

---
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


<!-- @trace
source: idd-589-commits-on-default
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: Verify gate parsing fails closed

The verify gate SHALL read the verify master comment as GitHub renders it (the comment's `body_html`), so that every table a person sees on GitHub is a table the gate reads and nothing GitHub hides is read, and SHALL report exactly one of `clean`, `not_clean`, or `unparseable`, together with the counts of Blocking, In-scope fix, Follow-up and Rejected findings, the count of Follow-up findings of severity CRITICAL, HIGH, P0 or P1, and whether the verify ran degraded (`process_gaps`: the words `process gaps` or `cross-model pass incomplete` anywhere in the visible text, in any case, or a reviewers line that says fewer reviewers completed than were dispatched). Every line of visible text counts — in a paragraph, a list item, a heading, a summary or raw text in a details block — except code blocks; a line break inside an inline element (emphasis, a link) ends a line as any other does. It SHALL report `unparseable` when the verdict line or the classification table cannot be found, when there is more than one verdict-like line outside table cells or the verdict line is inside a quote, list or details block (verdict-like: a line that opens with a bold upper-case word, also after an emoji or inside italics; a line that starts with PASS, PASSED, FAIL, FAILED or CONDITIONAL in upper case; a line that starts with a `Verdict:` label; a heading that holds one of those words), when a line, a heading or a bold label outside the tables starts with a class name (Blocking, In-scope fix, Follow-up, Rejected, Needs decision, plural forms and any case included, also after an emoji), when a table has a `Severity` column and no `Action` column, when a PASS report does not carry exactly one line `X / Y reviewers completed` with Y above zero and X not above Y, when a classification value is not one of Blocking, In-scope fix, Follow-up, Rejected or Needs decision, when the verdict is PASS while the table contains a Blocking finding, when the verdict is FAIL while the table has no Blocking, In-scope fix or Needs decision finding, when a cell naming one of the five classes stands in a table without an `Action` column or a line of text with pipes names one, in any case, outside any table, when a table header ends in a decorated `Action`, when the verdict line does not state its blocking count, states counts that differ from the tables (findings tables inside a details block count), or omits the rejected count while the tables have a Rejected finding, when a table has an `Action` column that is not its last column, when a PASS report has no coverage line, more than one, one that says fewer requirements were addressed than exist, or one that counts no requirement (`0 / 0`), and, when the commit to be merged is given, when the report does not carry exactly one top-level `**Reviewed**` line whose head is that full commit and, when a base is given, whose range starts at that base. It SHALL report `clean` only when the verdict is PASS, the tables hold no Blocking finding and every In-scope fix finding has severity LOW, INFO or P3; it SHALL report `not_clean` when the verdict is FAIL or an In-scope fix finding of any other severity remains (decision of 2026-11-10, comment 6761657951: a merge is held by Blocking findings and by In-scope fix findings above LOW, not by LOW ones). The severity of a row is the most severe severity word in its Severity cell, in the order CRITICAL, P0, HIGH, P1, MEDIUM, P2, LOW, P3, INFO; an In-scope fix or Follow-up row whose Severity cell has no such word is `unparseable`. The count of In-scope fix findings that did not hold the merge SHALL be reported as `low_in_scope`. The same verdict words and class names in the middle of a sentence are not read (a named limit: the gate reads where a line starts, not what a sentence means). A Rejected finding, a serious Follow-up finding and a degraded verify do not change the status; the close stage stops on them. `idd-all` SHALL treat `unparseable` exactly like a failed guardrail: no merge, no close, and the reason in the run report.

#### Scenario: Classification table is missing

- **WHEN** the gate reads a verify comment whose verdict line says PASS but which has no classification table
- **THEN** the gate reports `unparseable` with the reason that the table was not found and that a report without findings keeps the table with its header row only, and `idd-all` stops at verified

##### Example: a report without a finding

| Under `### Findings` | status | The reason holds `with no findings, keep the table with its header row only` |
| --- | --- | --- |
| the header row and the divider, no other row | clean | no |
| the sentence `No findings.` and no table | unparseable | yes |

#### Scenario: Verdict contradicts the table

- **WHEN** the gate reads a verify comment whose verdict line says PASS and whose table has one Blocking row
- **THEN** the gate reports `unparseable` with the reason that the verdict contradicts the table

#### Scenario: A second verdict or a finding outside the table

- **GIVEN** a report whose verdict line says PASS with 0 blocking, an empty findings table, complete coverage and `6 / 6 reviewers completed`
- **WHEN** one more block is added to it
- **THEN** the gate reports the status in the table below

##### Example: the added block and the status

| Added block | status |
| --- | --- |
| nothing | clean |
| `❌ **FAIL** — 2 blocking` | unparseable |
| `***FAIL***` | unparseable |
| `Verdict: FAIL` | unparseable |
| `FAIL — the cross-check did not hold` | unparseable |
| the heading `## Verify: #42 — round 2 → FAIL` in place of `## Verify: #42` | unparseable |
| `### Blocking findings (2)` and a list | unparseable |
| `### ❌ Blocking` and a list | unparseable |
| `- Blocking: the merge is wrong` | unparseable |
| `**Blocking finding**: the merge is wrong` | unparseable |
| `### Follow-ups` and a list | unparseable |
| a table `# / Severity / Finding` with a CRITICAL row | unparseable |
| a sentence: 第 1 輪判定 FAIL，那一輪的 2 項 Blocking 都已修 | clean |

#### Scenario: A degraded verify is reported

- **GIVEN** a report that is otherwise clean
- **WHEN** the gate reads its reviewers line and looks for the degraded markers
- **THEN** it reports the values in the table below

##### Example: reviewers line, markers and the result

| Reviewers line | Marker in the report | status | `process_gaps` |
| --- | --- | --- | --- |
| `6 / 6 reviewers completed` | none | clean | false |
| `5 / 6 reviewers completed` | none | clean | true |
| `6 / 6 reviewers completed` | `### Process gaps` | clean | true |
| `6 / 6 reviewers completed` | `### ⚠ Process Gaps` | clean | true |
| `6 / 6 reviewers completed` | `**Process Gaps**: …` | clean | true |
| none | none | unparseable | — |
| `0 / 0 reviewers completed` | none | unparseable | — |
| `7 / 6 reviewers completed` | none | unparseable | — |
| two reviewers lines | none | unparseable | — |

#### Scenario: Low in-scope findings do not hold a merge

- **GIVEN** a report whose verdict line says PASS, with 0 Blocking findings and complete coverage
- **WHEN** the gate reads the Severity cells of its In-scope fix rows
- **THEN** it reports the status in the table below

##### Example: status by the In-scope fix rows

| Severity cells of the In-scope fix rows | status | `low_in_scope` |
| --- | --- | --- |
| no In-scope fix row | clean | 0 |
| `LOW` | clean | 1 |
| `INFO`, `LOW`, `P3` | clean | 3 |
| `MEDIUM` | not_clean | 0 |
| `LOW`, `HIGH` | not_clean | 1 |
| `LOW (one reviewer says HIGH)` | not_clean | 0 |
| `P2` | not_clean | 0 |
| `soon` | unparseable | — |


<!-- @trace
source: idd-481-no-answer-is-no-yes
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/lib/ghread.py
  - plugins/issue-driven-dev/scripts/lib/rendered.py
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/intent.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/raw-row-lowercase.md
  - plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/run_parallel.py
  - plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/coverage-zero.md
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/br-in-emphasis.md
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/coverage-zero.html
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/raw-row-lowercase.html
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/br-in-emphasis.html
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: idd-close honors the orchestrated directive from idd-all

When `/idd-close` is invoked with the `ORCHESTRATED BY /idd-all` directive, it SHALL apply these defaults instead of asking the user: when Step 1.55 reports commits not on the default branch, or Step 1.6 reports any warning (a checked item without a matching commit or artifact, a checked item whose file the issue added and then deleted, or a final-state check that could not run), it SHALL stop without closing and report why; follow-up mentions found by Step 3.5 SHALL be filed as issues per the IC_R011 default; a non-empty Residue read by Step 3.6 SHALL be recorded as residue without filing an issue; a document that the Step 6.3 doc-sync sweep finds stale SHALL NOT be committed and SHALL instead be listed in the closing summary under `### Doc-sync 檢查`; the Step 6.5 distribution sync SHALL ask the user when the interaction is attended and SHALL be skipped, with the command to run listed in the report, when the interaction is unattended. Without the directive, `/idd-close` SHALL behave exactly as before.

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

#### Scenario: Unattended distribution sync is skipped

- **GIVEN** `/idd-close` runs with the orchestrated directive in an unattended run
- **AND** Step 6.5 detects a plugin distribution
- **WHEN** Step 6.5 runs
- **THEN** no distribution command is executed, and the run report lists the command that would have run

#### Scenario: Manual close is unchanged

- **WHEN** a user runs `/idd-close #<N>` without the orchestrated directive
- **THEN** every existing question in `/idd-close` is asked exactly as before

##### Example: the Step 1.6 row of the orchestrated close table

- **GIVEN** the table of stops under `## Orchestrated close` in `skills/idd-close/SKILL.md`
- **WHEN** the `close-semantic-final-state` suite reads the row for Step 1.6
- **THEN** the row names a checked item whose artifact the issue deleted and a final-state check that could not run, and its default is to stop without closing


<!-- @trace
source: idd-324-fix2
updated: 2026-12-18
tests:
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
-->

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

---
### Requirement: idd-all states which outward actions it runs without asking

`skills/idd-all/SKILL.md` SHALL carry a section headed `## 權限` that lists, as two closed tables, the outward actions `idd-all` itself starts: the actions it runs and then reports with an `Undo:` line, and the actions it asks a person about first. The basis SHALL be Foresay's `reversible` property: the state can be restored, no cost is unrecoverable, and nothing has been observed by another party. An outward action of `idd-all` that is on neither table SHALL be asked about first; no action SHALL be added to the first table because it resembles one that is there. An action a sub-skill starts follows that sub-skill. Where the rules of the person running `idd-all` are stricter than the section, those rules apply.

`idd-all` SHALL open the pull request of its run, and SHALL refresh the body of a pull request the same run opened earlier, without asking only when `close-stage.py pr-check` prints `"status": "open"`. The check reads the title and the body the run is about to send and the default branch as the local clone has it, and SHALL answer `ask` with a reason when any of these holds: the title is empty; the title or the body mentions an account (an `@` followed by a letter or digit and not preceded by a letter or digit, or an `@` written as a character reference; this is wider than what GitHub notifies on, and the extra cases only ask); the title or the body has a close keyword next to an issue reference; a `CODEOWNERS` file exists on the default branch at `.github/CODEOWNERS`, `CODEOWNERS` or `docs/CODEOWNERS` (opening the pull request would request a review from a person); or the default branch cannot be fetched or read. The check fetches the default branch before it looks for `CODEOWNERS`, so a file added during the run counts. The pull request is opened in the repository the run pushed its branch to, from the run's branch to the default branch, with no reviewer and no assignee. The privacy self-review of the title and the body stays with the model and is not part of this check. When the check answers `ask`, an attended run SHALL ask the person and an unattended run SHALL NOT open the pull request and SHALL NOT change one that is already open: the branch stays pushed and the run report names the reason. A push of the run's branch that fails SHALL stop the phase before any pull request is opened.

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


<!-- @trace
source: idd-650-delete-with-lease
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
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

<!-- @trace
source: verify-stop-modes
updated: 2026-11-21
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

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

<!-- @trace
source: idd-595-fix1
updated: 2026-11-22
code:
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/close-stage.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

#### Scenario: The PR body reads the gate without recording a round

- **GIVEN** a run with stop mode `early` that stopped without a merge after round 2
- **AND** a new verify report appears on the same commit before Phase 5
- **WHEN** Phase 5 reads the gate and `next` in their read-only form to write the PR body
- **THEN** the round record still holds 2 rounds and `next` still answers stop
- **AND** the close stage stops without merging, because the newest report is not the round the stop mode judged

<!-- @trace
source: idd-595-fix4
updated: 2026-11-22
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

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

---
### Requirement: A run with a stop mode leaves a record of how its verify loop ended

When `/idd-all` runs with a stop mode and `close-stage.py next` answers anything other than `fix`, the Phase 4 block that runs `next` SHALL append one JSON line to the stop-mode record through `scripts/stop-mode-log.py append`. The line SHALL carry the repository, the issue, the run's `created_at`, the mode, the decision, whether `next` answered merge (`next_merge`; not whether the run merged, because the close stage can still stop it), `decided`, the reason, and every recorded round with its status, Blocking count, In-scope count and report id. The record file SHALL be `~/.claude/.idd/stop-mode-runs.jsonl` unless `IDD_STOP_LOG` names another path, outside every repository. A run without a stop mode, a `fix` answer, a run with no readable run state, or a run another `/idd-all` replaced (`replaced` in `next`'s answer or in the gate's answer, which the Phase 4 gate block has `close-stage.py gate --write-answer yes` write to `.claude/.idd/state/idd-all-gate-<N>.json` and the `next` block passes to `append` with `--gate-file`, because the two blocks are separate Bash calls) SHALL write nothing, because a replaced run no longer owns the run state on disk. `gate --write-answer yes` SHALL write that file inside the state directory opened one component of its path at a time without following a symbolic link (with search permission only where the platform can open a directory for that, `O_PATH` on Linux or `O_SEARCH` on macOS; elsewhere every directory on the path has to be readable), doing every step through that directory's descriptor, by a name without a directory, and never changing its working directory: it SHALL refuse a symbolic link at the name when it checks it, and in the state directory's path, instead of following it, and SHALL treat the write as failed, moving nothing, when that check cannot look at the name for another reason than that nothing is there (#639) (the final move replaces the entry at the name by then where the system lets a file replace it: a regular file, or a link put there after the check, which is replaced and never written through; a directory at the name is not replaced: the write fails with its warning and the directory stays, which `append` does not read), SHALL write a temporary file created exclusively by a relative name in that directory, set to mode 0600 whatever the umask, and move it into place, after which it SHALL check that the entry now at the name is the file it wrote (the same device and inode) and otherwise, also when it cannot look at the name at that point (#639; it looks once more to see what it removes), remove that entry by name (a link is removed, not followed; a directory only when it is empty; an entry the system refuses to remove, such as a directory that holds something or a link the state directory's permissions keep, stays, and the warning names it, gives the reason and says that the previous answer may still be there; a regular file that cannot be removed is emptied as an earlier answer is, without a second removal by name, checked against the file the gate found at the name after the move, so that a file put there since is left alone), and treat the write as failed (the move goes by name, so another entry put at the temporary name before it would be published; a process that can write the state directory can still change the answer after that check, as it could write the answer file itself), and when the write fails it SHALL remove the previous answer if that is a regular file (removal goes by name: whatever is at the name at that moment is removed, which is an entry of the state directory and never another path's content), or else empty it, but only after checking that the file it opened is a regular file with one link and is the file it found at that name (the same device and inode), because emptying changes the file itself, which every link to it shares, and only warn, saying that the previous answer may still be there when it could be neither removed nor emptied, its state could not be read, the state directory could not be opened, or the platform cannot do these steps relative to an open directory or has no `O_NOFOLLOW`, `O_DIRECTORY` or `O_NONBLOCK` (then the state directory counts as one that cannot be opened: the gate writes and removes nothing, and `append` writes no record); a failure to close the state directory's descriptor only warns as well; the gate's answer on stdout and its exit code SHALL NOT change, and without `--write-answer` no file SHALL be written. When the gate refuses its arguments but was given `--write-answer yes` with a working directory and an issue number it can use, read as flag and value pairs (a value is never taken for a flag, and a flag given twice with the same value counts once), it SHALL write no answer and SHALL remove or empty the previous one the same way, so that the next block does not take it for this round's. When it accepts its arguments and was given `--write-answer yes`, it SHALL remove or empty the previous answer the same way before it reads the report, so that a gate that ends before its write (interrupted or killed) leaves no answer for the next block to take as this round's; a gate whose process never gets that far (it cannot start, or ends while reading its arguments) is not covered by this. Because no step in the state directory changes the gate's working directory, a relative `--cwd` resolves as without the flag whatever happens to the directory the gate was started in meanwhile, a rename included, and on every platform. The gate block SHALL NOT write the file itself. Only for an answer that would otherwise be written, `append` SHALL read the gate's answer; a `--gate-file` that is not this issue's gate file in its state directory (its directory part, resolved once by the system with every symbolic link in it followed, has to be the state directory itself, compared by device and inode with the directory opened as below, so that a `..` after a link counts where it leads, also when the state directory holds a valid answer; a directory part the system cannot resolve, such as one through a missing directory, is unreadable), that is a symbolic link, or that is not a regular file SHALL be treated as unreadable, and it SHALL be opened by its name inside the state directory, opened the same way, not through the path as given, without following a symbolic link and without blocking, so that a FIFO there is refused, not waited on; when that answer was asked for (`--gate` or `--gate-file`) and is missing, empty, not JSON, not a JSON object, or carries a `round` other than `next`'s, a `next` answer without a `round` included, `append` SHALL write nothing and say why on stderr; a value it prints from an answer SHALL be escaped so that it cannot reach the terminal as a control character or start a line of its own (#639). A failure to close the state directory's descriptor SHALL only warn there too: the answer that was opened is read and its descriptor closed. A fix answer, a replaced `next` answer, a run with no readable run state and a run without a stop mode SHALL write nothing without reading the gate's answer and without a message. The `next` block SHALL say not to run it again for a record that was not written. The gate file SHALL go with the run it belongs to (#639): `close-stage.py reset` SHALL remove it, through the function the gate uses, under the same checks of the token and of `--run-id` as the run state, also when it keeps the run state and the result (`--keep-stopped`, or a result that may record a merge), and `close-stage.py init` SHALL remove it when it writes a run over an earlier one. Phase 6 deletes it with the run state by that `reset`. A record whose last line has no newline SHALL get one before the next line is appended. A run replaced earlier, before its gate read the run state, cannot be told apart this way; telling it apart needs the run's identity from its own init (#618). The record file SHALL be created with mode 0600, and a symbolic link at its path SHALL NOT be followed (the append fails and only warns). A failed append SHALL print a warning and SHALL NOT change the run. `stop-mode-log.py summary` SHALL group the records by mode, taking the last line written for each (repository, issue, `created_at`), and SHALL count merge answers as such, not as merged runs. A line that parses as JSON but is not shaped like a line `append` writes (no string `mode`, `rounds` not a list of objects, a `reason` that is not text, or a key that cannot be compared), and a line that is not UTF-8, SHALL be counted as unreadable, not stop `summary`; the text output SHALL print the mode, each to-fix sequence and each reason with their control characters (C0 and C1) escaped, and `summary --json` SHALL escape every character that is not printable (C0, C1, DEL and bidi controls included) as JSON does, so that it reads back as the stored text (#639).

#### Scenario: A stop answer of a run with a stop mode is recorded once per run

- **GIVEN** a run with stop mode `exhaustive-blocking` and one recorded round
- **WHEN** `next` answers stop, and is asked again with the same answer
- **THEN** the record has two lines for the run and `summary` counts the run once

##### Example: what append writes

| Run | `next` answer | Lines appended |
| --- | --- | --- |
| stop mode `early`, one round | stop, merge true | 1 |
| stop mode `exhaustive-blocking`, two rounds | stop, merge false | 1 |
| stop mode `exhaustive-blocking` | fix | 0 |
| no stop mode | stop | 0 |
| no run state | stop, undecided | 0 |
| stop mode `early`, `next` answered `replaced` | stop, undecided | 0 |
| stop mode `early`, the gate answered `replaced`, `next` answered without the flag | stop, undecided | 0 |
| stop mode `early`, the gate's answer empty, not JSON or not an object | stop, undecided | 0 |
| stop mode `early`, the gate's answer from another round | stop, merge true | 0 |
| stop mode `early`, the gate's answer with a round | stop, undecided, without a round | 0 |
| stop mode `exhaustive-blocking`, the gate's answer empty | fix | 0, and no message |

#### Scenario: A failed append does not change the run

- **GIVEN** a record path that cannot be written
- **WHEN** the Phase 4 `next` block runs
- **THEN** it prints a warning, `NEXT_JSON` and `NEXT_RC` are the answer of `next`, and the block's own result is unchanged

#### Scenario: The summary does not claim a merge

- **GIVEN** a record whose `next` answered stop with merge true
- **WHEN** `summary` is run
- **THEN** it counts one merge answer for the mode, says `next answered merge`, and has no `merged` count

#### Scenario: The gate's answer file is written and read through the state guards

- **WHEN** the Phase 4 gate block runs and the `next` block reads the gate's answer
- **THEN** the file is written only by `close-stage.py gate --write-answer yes` through the run state's guards, and `append` reads only this issue's regular gate file, never through a symbolic link

##### Example: the gate writes its answer without following a symbolic link

- **GIVEN** a run state for issue 7
- **WHEN** `gate` runs without `--write-answer`, then with `--write-answer yes`, then with a symbolic link at `idd-all-gate-7.json` to another file, then with the move into place failing over an earlier answer put back at the name just before the move, then with that move failing and that earlier answer not removable, then with the state directory itself a symbolic link, then with that move failing over an earlier answer put back there that can be neither removed nor emptied, then over one that is hard-linked to another path and cannot be removed, then with another file put at the name before the earlier answer could be removed, then with another file, linked to a path outside the state directory, put at the name just before a removal that succeeds, then with a symbolic link to a file outside the state directory put at the name right after the check found none there, then with another file put at the temporary name just before the move, then with a symbolic link to a file outside the state directory put there instead, then with an empty directory, then with a directory holding a file, then with a regular file at a name that cannot be removed afterwards, then with a link at a name that cannot be removed afterwards, then with a regular file at a name that cannot be removed that another file replaces before the emptying, then with the same but a name that could be removed a second time, then with every step of a write recorded, then with the steps recorded of a failed move that removes the earlier answer and of one that cannot remove it, then with the move failing and the earlier answer's state unreadable, then on a platform that cannot do these steps relative to an open directory, then on one without `O_NOFOLLOW`, one without `O_NONBLOCK` and one without `O_DIRECTORY`, then with arguments it refuses (an empty `--base`) over an earlier answer, then with `--repo --write-answer yes` (a value that reads like the flag), then with `--write-answer yes` given twice and an empty `--base`, then under an ancestor directory that can be searched but not listed, then under umask 477, then interrupted before its write over an earlier answer, then with `--cwd` relative to the directory the gate was started in, which is renamed while the previous answer is cleared, then with a directory at the name, then with the state directory's descriptor reporting an error when it is closed
- **THEN** the first leaves no gate file; the second writes the gate's answer as printed, mode 600; the third leaves the other file unchanged, warns, and prints the same answer with the same exit code as the first; the fourth warns, prints the same answer with the same exit code, removes the earlier answer and leaves no temporary file; the fifth prints the same answer with the same exit code, leaves the earlier answer empty and does not say it may still be there; the sixth prints the same answer with the same exit code as without the flag in that directory, writes nothing through the link and warns that the previous answer may still be there; the case where the earlier answer can be neither removed nor emptied (the warning about the failed write itself says so) and the case where it is hard-linked to another path and cannot be removed print the same answer with the same exit code and warn that the previous answer may still be there, the hard-linked one leaving the other path's content unchanged; with another file put at the name it prints the same answer with the same exit code, leaves that file as it is and warns that the previous answer may still be there; with the removal that succeeds, the name is gone and the path outside keeps its content; with the link put at the name after the check, it prints the same answer with the same exit code and does not warn, the name is a regular file holding that answer, mode 600, the file the link led to keeps its content and no temporary file is left; with another file put at the temporary name it prints the same answer with the same exit code, warns that the answer was not written and leaves no file at the name, and with the link the same, leaving no link at the name and the file it led to unchanged, with the empty directory the same, leaving nothing at the name, and with the directory holding a file the same but leaving it as it is and warning that the previous answer may still be there, and with the file that cannot be removed the same, leaving it empty, and with the link that cannot be removed the same but leaving the link, naming it and the reason, the file it leads to unchanged, and with the file replaced before the emptying the same, whether or not the name could be removed a second time, leaving that file as it is and warning that the previous answer may still be there and why the removal failed; every recorded step of a write names each of its files, both ends of the move included, without a directory, and is given the state directory's descriptor for it (for each end of the move), the gate not being in the state directory, the temporary file being opened with `O_CREAT` and `O_EXCL`, and so does every recorded step that removes the earlier answer, or empties it when it cannot be removed, each after the failed move, and the step that removes an empty directory the move put at the name; with the earlier answer's state unreadable, and on the platform without steps relative to an open directory and on each of the three without a flag (where it also makes no temporary file), it prints the same answer with the same exit code, warns that the previous answer may still be there and leaves the earlier answer as it was; the refused arguments print what they print without the flag, with the same exit code, and leave no earlier answer; the value that reads like the flag leaves the earlier answer as it was, the flag given twice clears the earlier answer, under the search-only ancestor the gate file is written where the platform can open a directory for search only, and otherwise no gate file is written and the gate warns (an account that can list the directory anyway does not test it), and under umask 477 it is mode 600; the interrupted gate ends by the interrupt the case raises while the report is read (status 130), its working directory unchanged, and leaves no earlier answer; with the renamed directory it prints the same answer with the same exit code as without the flag and writes that answer to the gate file; with the link put at the name after the check, the name is that link at the moment the move runs; with the directory at the name it prints the same answer with the same exit code, warns that the answer was not written and leaves the directory and no temporary file; with the descriptor that does not close it prints the same answer with the same exit code, writes that answer to the gate file and warns each time; in none of these cases does the gate change its working directory, a case in which it tries being counted as failed, also when the gate ends by an exception: every gate run here, those run as a command included, is watched for it and counted

##### Example: append reads only this issue's gate file and never through a symbolic link

- **GIVEN** a run state for issue 41 with a stop mode and a `stop` answer from `next`
- **WHEN** `--gate-file` is a symbolic link to a readable answer, a file named `idd-all-gate-41.json` in a directory outside the state directory, a path in the state directory whose `..` after a symbolic link leads outside it, while the state directory holds a valid answer, issue 42's gate file, a directory, a FIFO with no writer, a path through a missing directory (`missing/..`) while the state directory holds a valid answer, a file of that name in a directory elsewhere that a second path lookup would report as the state directory, and then issue 41's regular gate file, also when a later lookup of its directory part would answer another directory
- **THEN** the first eight write no record and say why (the seventh that it cannot be read, the eighth that it is not this issue's gate file) (the first that it cannot be read, the second, the third and the fourth that it is not this issue's gate file, the fifth and the sixth that it is not a regular file, without waiting on the FIFO), and the last writes one, looking its directory part up once, opening the gate file by its fixed name relative to the descriptor `open_state_dir` returned, which opened the state directory one component at a time, each relative to the one before and without following a link, also under an ancestor of the state directory that can be searched but not listed where the platform can open a directory for search only (`O_PATH`, `O_SEARCH`); without such an open no record is written there, and an account that can list the directory anyway does not test it

##### Example: a gate file whose type cannot be read is not kept open

- **GIVEN** a run state for issue 41 with a stop mode, a `stop` answer from `next` and issue 41's regular gate file
- **WHEN** `append` runs with `--gate-file` and reading the opened file's type fails
- **THEN** it says the file cannot be read, closes the descriptor it opened, ends with status 0 and writes no record

##### Example: a state directory that changes after the check is not used

- **GIVEN** a run state for issue 41 with a stop mode, a `stop` answer from `next` and issue 41's regular gate file
- **WHEN** a component of the state directory's path is swapped for a symbolic link after the check, then the check inside `open_state_dir` raises its `Stop`, then the platform has no `O_NOFOLLOW`, then no `O_NONBLOCK`, then no `O_DIRECTORY`, and then cannot do the steps relative to an open directory
- **THEN** `open_state_dir` does not follow the link, and each time `append` says the state directory cannot be used, ends with status 0 and writes no record

##### Example: the gate block has the gate write its answer

- **GIVEN** the Phase 4 gate block of `idd-all`
- **WHEN** its text is read
- **THEN** the command that sets `GATE_JSON`, its continued lines joined and without what follows a ` #`, read as shell words with their quotes kept, is `python3`, the plugin's `scripts/close-stage.py`, `gate` and exactly the arguments `--cwd "$CWD" --repo "$GITHUB_REPO" --issue "$N" --sha "$HEAD_SHA" "${GATE_BASE[@]}" --write-answer yes`; no command in it names the gate file, and nothing in it writes to a file (a redirect goes only to a descriptor number, `-` or `/dev/null`, so `>&word` with another word counts as a file, and there is no `tee`, by its name or a path, quoted or not); run with stand-ins for `gh`, `git`, `jq` and `python3` as the only commands on its path, the block ends with 0, calls no other command, by name or by path (every command bash runs, recorded through its `DEBUG` trap with command substitutions included, is one of these or `case`, `[`, `echo` or `exit`; only `gh repo view`, `git fetch`, `git rev-parse` and `git merge-base`, `jq`, and `python3` once, for the gate) and leaves no entry of any kind in its directory or home that was not there before

#### Scenario: one look at the answer file fails

- **WHEN** the gate writes its answer, or `append` reads it, and a single look at the name or a single close reports an error
- **THEN** the gate's answer on stdout and its exit code do not change, nothing that was there before the check is replaced, and what is left at the name is removed or named

##### Example: a look at the name that fails

| the look that fails | what is at the name | the gate | afterwards |
| --- | --- | --- | --- |
| the one before the move | a symbolic link to a file outside | warns that the answer was not written | the link and the file outside are as they were, and no temporary file is left |
| the first one after the move | the file the gate wrote | warns that the name could not be looked at after the move | nothing is at the name |
| the first one after the move | a symbolic link to a file outside | warns the same way | the link is gone, and the file outside is as it was |
| the first one after the move | a symbolic link that cannot be removed | warns, names the link and says why it stays | the link is there |
| every one after the move, that for the temporary file included | the file the gate wrote | warns that the previous answer may still be there, and gives the error of the look as the cause | not said |

- **GIVEN** a run state for issue 7 and a gate run with `--write-answer yes`
- **WHEN** the look of the first column reports an error other than that nothing is there
- **THEN** the gate prints the same answer with the same exit code as without the flag, and the outcome is that of the row

##### Example: a descriptor that does not close

- **GIVEN** a run state for issue 41 with a stop mode, a `stop` answer from `next` and issue 41's regular gate file
- **WHEN** `append` runs with `--gate-file` and closing the state directory's descriptor reports an error after the gate file was opened
- **THEN** it warns, writes the record, ends with status 0 and leaves no descriptor of the gate file open

#### Scenario: the answer file goes with the run

- **WHEN** `close-stage.py reset` or `init` removes or replaces the run of an issue whose gate left its answer file
- **THEN** the answer file is gone as well

##### Example: reset and init remove the answer file

| the command, with a run and a gate's answer of issue 7 there | the run | the gate's answer |
| --- | --- | --- |
| `reset` | removed | removed |
| `reset`, and the gate writes its answer after the first look and before `reset` has the lock | removed | removed |
| `reset --keep-stopped yes`, the run stopped without a merge | kept | removed |
| `reset --run-id` of another run | kept, exit 4 | kept |
| `init` | replaced | removed |

- **GIVEN** the run state and `idd-all-gate-7.json` in the state folder
- **WHEN** the command runs
- **THEN** the outcome is that of the row; and a `reset` where nothing is there makes no state folder

#### Scenario: what a gate answer holds does not reach the terminal as it is

- **WHEN** `append` refuses a gate answer because of its `round`, or `summary --json` prints a stored reason, and the value holds control characters
- **THEN** the output holds them escaped only

##### Example: a round that does not match, and a stored reason

- **GIVEN** a gate answer whose `round` is a text with an escape sequence, a C1 control, a bidi control and a line feed, and a record whose reason holds the same kinds of characters and two Chinese ones
- **WHEN** `append` runs with that answer and `next`'s round 2, and `summary --json` reads that record
- **THEN** `append` writes no record and prints one line of printable ASCII; `summary --json` prints no character that is not printable, prints the Chinese ones as they are, and its output reads back as the stored text

---
### Requirement: idd-all reads every argument in bash and zsh

`/idd-all` Step 0.2 SHALL read every argument it is given, in any order, under both bash and zsh: the block loops over the arguments without an array index, so the last argument is read in zsh as in bash. Each flag keeps its meaning, its conflict checks and its value rules.

#### Scenario: A trailing flag is read under zsh

- **GIVEN** the Step 0.2 block run under zsh
- **WHEN** the arguments end with `--review`
- **THEN** the run records `--review`, as it does under bash

##### Example: idd-all reads the last argument in both shells

| Arguments | Under bash and under zsh |
| --- | --- |
| `#5 --review` | `REVIEW_FLAG=--review` |
| `#5 --stop=early` | `STOP_FLAG=early` |
| `#5 --stop exhaustive-all --pr` | `STOP_FLAG=exhaustive-all`, `PR_FLAG=--pr` |
| `#5 --cwd=/tmp/x` | `CWD_FLAG=/tmp/x` |
| `#5 --stop --review` | aborts: `--stop needs a value` |
| `#5 --in-chain` | `IN_CHAIN=1` |
| `#5 --no-pr` | `PR_FLAG=--no-pr` |
| `#5 --stop=early --stop early`, and the two spellings the other way round | aborts: `--stop was given more than once` |

---
### Requirement: The close stage deletes the run's merged branch

After `close-stage.py run` merged the pull request of a run, and after the `/idd-close` call that follows it has returned (whether or not it closed the issue), `idd-all` SHALL run `close-stage.py delete-branch --cwd <clone> --repo <owner/repo> --issue <N>` without asking the user first. `idd-all` SHALL NOT run it for a run whose close stage did not merge a pull request: a run that carries `--review` or `--in-chain`, a `direct-commit` run, a `meeting` issue, or a run whose close stage stopped.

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


<!-- @trace
source: idd-652-unreadable-rebase
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/close-stage-rerun.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: The close stage gives no process GIT_CONFIG

No process that `close-stage.py` starts SHALL get `GIT_CONFIG` from the environment of its caller (#667), in a run that names its issue as in a rest run: `git config` takes it for the file it reads and writes, so the clean-up of `delete-branch`, which removes the section of the run's branch from the git config of the clone, would remove it from that file instead and leave the clone's section in place. Every process `close-stage.py` starts goes through one of two functions, each of which gives it the caller's environment without `GIT_CONFIG`: `run_cmd` of `lib/ghread.py`, and, for the reads of `lib/reststate.py` in a directory a rest run made, `_out` of that module. Other variables of git's environment that move a write (`GIT_DIR`, `GIT_COMMON_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`) are not part of this requirement: `run_cmd` passes them on in the close stage of a run that names its issue (#675); `_out` gives none of them to the process it starts.

#### Scenario: delete-branch with GIT_CONFIG set

- **WHEN** `close-stage.py delete-branch` runs after the close stage merged the pull request, with `GIT_CONFIG` naming a file outside any repository
- **THEN** the branches are handled as without it, the section of the run's branch is removed from the clone's git config, and the file `GIT_CONFIG` names is as it was

##### Example: delete-branch under GIT_CONFIG

| with `GIT_CONFIG` naming | the command | afterwards |
| --- | --- | --- |
| a config file outside any repository that has a section for the run's branch | `delete-branch` after the close stage merged pull request 9, both branches at its head | both branches are deleted and the clone is on the default branch; that file is as it was; the config of the clone can be read and has no key of the branch and no header of its section |

- **GIVEN** a run whose close stage merged pull request 9, and `GIT_CONFIG` naming the file of the first column
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** it is as the last column says

---
### Requirement: The existing-work check prints no text of a pull request

`scripts/check-existing-work.sh` reads the bodies of open and merged pull requests to tell whether one declares the issue, and anyone can open a pull request. Its answer SHALL carry the numbers, branch names, addresses and evidence kinds of the pull requests it found, and SHALL NOT carry a word of their titles or bodies, so that nothing another person wrote reaches the agent through it.

#### Scenario: a pull request declares the issue in its body

- **WHEN** an open pull request says `Refs #258` and another mentions #265 in a sentence
- **THEN** the answer names both pull requests by number and holds neither sentence

##### Example: the existing-work check prints no text of a pull request

| Pull request body | In the answer |
| --- | --- |
| `Refs #258` and more text | `PR #10`, kind `E1`; not the text |
| a sentence that mentions #265 | `PR #11`, kind `E2`; not the sentence |

---
### Requirement: The state of a run does not show in git status

Before `mark_unattended` or `close-stage.py` first writes in `.claude/.idd/state/`, it SHALL ask git whether it ignores that folder and, when git does not, SHALL add the rule to the `info/exclude` of the repository's common git directory through the shared exclude writer, in a block of its own. No tracked file and no `.gitignore` SHALL be changed. A rule that cannot be added SHALL be reported in one line and SHALL NOT stop the run.

Where `.claude/` cannot be written, or git still shows the folder after the rule was added (a `.gitignore` that takes it back in), `mark_unattended` SHALL write the marker to `idd-unattended.json` in the git directory of that working tree, and `is_unattended` and `clear_unattended` SHALL find it there. Each of the two places SHALL be judged by its own age: a fresh marker in one SHALL count whatever the other holds, and only a stale one SHALL be removed. The clean-tree check of the branch setup SHALL NOT count files below `.claude/.idd/state/`. When neither can be written, `mark_unattended` SHALL return 1 and print one line that names the file; `idd-all` SHALL go on and put that line in the Action items.

#### Scenario: a repository without an ignore rule

- **WHEN** an unattended `/idd-all` starts in PR mode in a repository that has no rule for `.claude/.idd/`
- **THEN** the marker is written, `git status` shows nothing, and the branch setup goes on

##### Example: the state of a run and git status

| repository | written | `git status --porcelain` | `info/exclude` |
| --- | --- | --- | --- |
| no rule, the marker at its top or in a subfolder | the marker | empty | gains the rule |
| no rule, a linked worktree | the marker | empty | the common one gains the rule |
| ignores the folder already | the marker | empty | as it was |
| no rule, `close-stage.py init` | the run state | empty | gains the rule |
| `.claude` cannot be written | the marker, in the git directory | as it was | as git allows |
| its `.gitignore` takes the folder back in | the marker, in the git directory | empty | gains the rule |
| `.claude` cannot be written, and there is no git directory | nothing; exit 1 and one line | no repository | none |

<!-- @trace
source: idd-404-run-state-ignored
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/lib/unattended-state.sh
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/scripts/lib/runtime-ignore.sh
  - plugins/issue-driven-dev/references/unattended-contract.md
tests:
  - plugins/issue-driven-dev/scripts/tests/unattended-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
-->

---
### Requirement: The spec preflight is asked before anything is made

`idd-all` SHALL run `scripts/spec-preflight-early.sh` after it printed the path and before it writes the unattended marker, takes the tree lock, or makes a branch. The helper SHALL ask `spec-change.py preflight`, the one `idd-implement` asks, and write nothing. Rest mode SHALL ask before the run starts, where every answer is one line and none stops the run, because the queue can hold issues that need no spec, and again for each issue it hands out, where a stop is the stop of that issue; a batch of named issues SHALL ask once, with every issue; `idd-all-chain` SHALL ask once, before its cluster branch, and its sub-runs SHALL NOT ask.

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

<!-- @trace
source: idd-646-spec-preflight-early
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/scripts/spec-preflight-early.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/references/config-protocol.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-preflight-early/test.sh
  - plugins/issue-driven-dev/scripts/tests/claim-tree/test.sh
-->

---
### Requirement: A taken branch name does not stop the run

When the name `idd-all` derived for the branch of an issue is already a branch of the clone or of origin, and the existing-work check did not name that branch as work to continue, the branch setup SHALL let `scripts/take-branch.sh` choose and check out the branch, in attended and unattended runs alike, and SHALL NOT ask. It SHALL print the branch it took on the `→ Branch:` line.

The helper SHALL apply the first of these rows that fits (closed list):

1. The branch is in the clone, all its commits are on origin's default branch, and origin has no branch of that name: it is moved to origin's default branch and used. When another working tree has it checked out, row 2's new branch is made instead.
2. Its tip, in the clone or on origin, is the head commit of a merged pull request: it is left as it is, and a new branch with the first free suffix `-2`, `-3`, … is made from origin's default branch.
3. It is in the clone with other commits: it is used, and brought up to origin's when origin only added to it.
4. It is only on origin: when the list of merged pull requests was read whole (fewer than 100) and a commit that is not on the default branch names the issue, with `(#N)` at the end of its subject or a line `Refs #N`, it is checked out and used. Otherwise as row 2, with one line that says it could not be told.

It SHALL stop, and change no branch, when the clone and origin have different commits on it, when origin does not answer, or when a checkout would write over a file git ignores. A list of pull requests that cannot be read SHALL NOT lead to a commit being dropped.

#### Scenario: a second run on the same issue

- **WHEN** an unattended PR-mode `/idd-all #19` finds a local `idd/19-weekly-sync` without commits of its own
- **THEN** the run works on that branch, from origin's default branch as it is now, and asks nothing

##### Example: the branch name of an issue is taken

| the branch | pull requests | the run works on |
| --- | --- | --- |
| here, no commit of its own, behind | none | the same branch, at origin's default branch |
| here, one commit | none | the same branch, with the commit |
| here, one commit | merged with that head | `-2`, from origin's default branch |
| the same, and `-2` is taken | merged with that head | `-3` |
| only on origin, one commit | merged with that head | `-2` |
| only on origin, one commit `(#19)` | none | the same branch, with the commit |
| only on origin, one commit | cannot be read | `-2` |
| only on origin, one commit `(#190)` | none | `-2` |
| here, behind origin's | none | the same branch, at origin's commit |
| here and on origin with different commits | none | stop; both are as they were |
| here, one commit | cannot be read | the same branch, with the commit |
| here, no commit of its own, checked out in another working tree | none | `-2` |
| here, no commit of its own; the default branch tracks a file git ignores here | none | stop; the file is as it was |

<!-- @trace
source: idd-391-name-taken
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/pr-flow.md
  - plugins/issue-driven-dev/scripts/take-branch.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/lib/runtime-ignore.sh
  - plugins/issue-driven-dev/scripts/lib/unattended-state.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/take-branch/test.sh
-->

---
### Requirement: Changing the branch keeps the files git ignores

Every `git checkout` that changes the branch, and every `git merge`, that a skill or a script of the plugin runs or tells a person to run SHALL carry `--no-overwrite-ignore`. `git pull` and `git switch` SHALL NOT be used for it: a fetch and such a merge take the place of the first. When git refuses, the step SHALL stop with git's reason, which names the files, and SHALL NOT go on as if the branch had changed.

#### Scenario: a file git ignores stands where the other branch tracks one

- **WHEN** a step returns to the default branch, which tracks `conf`, while `conf` is an ignored file of the working tree
- **THEN** the step stops, names `conf`, and `conf` has the content it had

#### Scenario: the degrade to direct-commit cannot return to the default branch

- **WHEN** Step 0.6 degrades the run and the checkout of the default branch fails
- **THEN** the run stops on the branch it made, which has no commits, and commits nothing

##### Example: a file git ignores is in the way

| step | `conf` is ignored here and tracked there | result | `conf` |
| --- | --- | --- | --- |
| Step 0.6 degrades and returns to the default branch | yes | stops on `idd/5-x` | as it was |
| Step 0.6 degrades and returns to the default branch | no | goes on from the default branch; the empty branch is deleted | absent |
| `idd-verify` checks out the head of a pull request | yes | stops on the branch it was on | as it was |
| `idd-verify` checks out the head of a pull request | no | the head is checked out, detached | absent |

<!-- @trace
source: idd-587-ignored-files
updated: 2026-12-20
tests:
  - plugins/issue-driven-dev/scripts/tests/checkout-keeps-ignored/test.sh
-->

---
### Requirement: The branch holds the default branch before a verify round

Before each verify round of a PR-path run, `idd-all` SHALL run `scripts/catch-up.sh`. When the branch of the issue is behind origin's default branch, the helper SHALL merge the commit it just fetched for that branch (not the remote-tracking branch, which a narrower refspec leaves old) with a merge commit whose subject ends with `(#N)`; it SHALL NOT rewrite a commit. After a merge `idd-all` SHALL run the CI gate on the new head before the round, and SHALL repair a failure first. A `--in-chain` run and a direct-commit run SHALL NOT do this.

The helper SHALL leave the branch as it was, say why in one line, and exit 0 when the merge conflicts, when tracked files have uncommitted changes, when a file that is not tracked stands where the default branch tracks one or needs a folder for one, when the branch is not one of the issue, or when git could not fetch or merge. The round SHALL go on then. Only a failed merge that could not be taken back SHALL stop the run (exit 4).

#### Scenario: another pull request landed during the run

- **WHEN** a pull request is merged on GitHub between the implementation of #7 and its verify round
- **THEN** the round reviews a tree that holds both, and the close stage does not stop because the branch is behind

##### Example: the branch before a verify round

| origin's default branch | the working tree | word | the branch |
| --- | --- | --- | --- |
| nothing new | clean | `current` | as it was |
| a new file | clean | `merged` | holds both |
| a new file | an untracked file elsewhere | `merged` | holds both |
| changes the file the issue changed | clean | `conflict` | as it was |
| a new file | a tracked file is changed | `skipped` | as it was |
| a new file | an ignored file at that path | `skipped` | as it was, and so is the file |
| a new file `conf/y` | an ignored file `conf` | `skipped` | as it was, and so is the file |
| a new file, and the refspec of the clone leaves the branch out | clean | `merged` | holds both |
| cannot be fetched | clean | `skipped` | as it was |

<!-- @trace
source: idd-619-catch-up
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/catch-up.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/catch-up/test.sh
-->

---
### Requirement: The branch setup starts over from the branch of the same issue

When the folder of a PR-path run is clean and on `idd/<N>` or `idd/<N>-…` of the issue the run is for, the branch setup SHALL return to the default branch by itself, without writing over a file git ignores, and go on; the branch SHALL keep its commits. On any other branch than the default one it SHALL stop, as before.

#### Scenario: the same issue is run again in its clone

- **WHEN** an earlier run of #19 stopped and left the folder on `idd/19-weekly-sync` with a commit, and `/idd-all #19` runs there again
- **THEN** the run goes on with that branch and its commit, and does not stop

##### Example: the folder is on a branch already

| the folder is on | after the branch setup |
| --- | --- |
| `idd/19-weekly-sync`, with a commit, for `/idd-all #19` | on `idd/19-weekly-sync`, with the commit |
| `idd/190-other`, for `/idd-all #19` | stopped, on `idd/190-other` |

<!-- @trace
source: idd-842-branch-of-the-issue
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/take-branch/test.sh
-->

---
### Requirement: An automatic merge needs the Round check line

The verify gate SHALL report what the report's `Round check:` line says: `cross_model` (`completed`, `not completed` or `not run`) and `severity_checked` (true only for `N / N covered` with equal numbers). Both SHALL be null when the report has no such line, more than one, or one that does not read; the status does not change. A `cross_model` other than `completed` SHALL set `process_gaps`. Every merge and push of the close stage, with a stop mode or without, SHALL stop at verified unless `cross_model` is `completed` and `severity_checked` is true, and SHALL say which is missing. The one exception is a merge that a person decided on and whose decision names the missing seat (requirement "A decision can merge a round without the cross-model seat"); `severity_checked` is needed there too.

#### Scenario: A complete-looking round without the cross-model seat

- **GIVEN** a clean report that says `5 / 5 reviewers completed`, has no process-gap section, and whose `Round check:` line says `cross-model not run (declined by the user)`
- **WHEN** the close stage reads it
- **THEN** the run stops at verified

##### Example: what the gate reads from the Round check line

| The line | status | `cross_model` | `severity_checked` | `process_gaps` |
| --- | --- | --- | --- | --- |
| `cross-model completed; severity 3 / 3 covered` | clean | completed | true | false |
| `cross-model not run (declined by the user); severity 0 / 0 covered` | clean | not run | true | true |
| `cross-model not completed (exit 1); severity 2 / 2 covered` | clean | not completed | true | true |
| `cross-model completed; severity not checked (…)` | clean | completed | false | false |
| `cross-model completed; severity 2 / 3 covered` | clean | completed | false | false |
| none, or two, or one in other words | clean | null | null | false |

##### Example: what the close stage does with the Round check line

| The line | Merge |
| --- | --- |
| `cross-model completed; severity 1 / 1 covered` | yes |
| `cross-model not completed (exit 1); severity 1 / 1 covered` | no |
| `cross-model completed; severity not checked (…)` | no |
| none | no |

<!-- @trace
source: idd-632-cross-model-record
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/edit-run/test.sh
  - plugins/issue-driven-dev/scripts/tests/auto-tag/test.sh
-->

---
### Requirement: Rounds that go round get one fix that writes the spec first

The verify gate SHALL report why the rounds go round in circles when the newest report's `Convergence:` line says so, and the round record SHALL keep it. When `next` would answer `fix` for such a round, it SHALL answer `fix` with `spec_first: true`, with or without a stop mode, and record that with the answer: `idd-all` then writes the class of defect as a requirement with a check that covers every place the rounds named, sees the check fail, and only then changes the code (`references/fix-rounds.md`). When an earlier fix of the run was such a one and the newest report still says so, `next` SHALL answer stop without a merge. The line SHALL NOT change an answer that is already stop, and the rules that end the loop stay as they are.

A run without a stop mode that reaches its round limit with findings left, Blocking ones included, SHALL open the pull request as for any round that is not clean, SHALL NOT merge, and SHALL list the findings that are left in the run report. Only a security vulnerability among the Blocking rows ends the run without a push.

#### Scenario: The loop does not end after the spec was written

- **GIVEN** a run with stop mode `exhaustive-all` whose third round got a fix with `spec_first`
- **WHEN** the report of the fourth round says the rounds still go round
- **THEN** `next` answers stop without a merge, and the pull request is open with the remaining findings listed

##### Example: next when the rounds go round in circles

| Stop mode | Newest report | An earlier `spec_first` fix | Answer |
| --- | --- | --- | --- |
| `exhaustive-all` | goes round | no | fix, `spec_first` |
| `exhaustive-all` | goes round | yes | stop, no merge |
| `exhaustive-all` | does not | yes or no | fix |
| none, round 1 of 2 | goes round | no | fix, `spec_first` |
| none, round 2 of 2 | goes round | no | stop, no merge |
| `exhaustive-blocking`, 0 Blocking | goes round | no | stop, merge |

##### Example: what becomes of a run at its limit

| What is left after the last round | The run |
| --- | --- |
| a Blocking finding | opens the pull request, does not merge |
| a Blocking finding that is a security vulnerability | ends without a push |

<!-- @trace
source: idd-782-rounds-that-go-round
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/plugin-dirs.py
tests:
  - plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh
  - plugins/issue-driven-dev/scripts/tests/reply-calibrate-header/test.sh
  - plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh
  - plugins/issue-driven-dev/scripts/tests/repo-current-name/test.sh
-->

---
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


<!-- @trace
source: idd-629-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/reviewrules.py
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
  - plugins/issue-driven-dev/scripts/lib/verifyhistory.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/plugin-dirs.py
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/scripts/verify-round.py
tests:
  - plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh
  - plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh
  - plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh
-->

---
### Requirement: A run that stops removes only its own record

`close-stage.py reset` with `--run-id` SHALL remove the run state of the issue only when the record carries that run id, looked at again under the lock that the removal holds; another run's record SHALL stay, with exit 4 and a message that says whose it is. Without a record there is nothing to remove, and it exits 0. The clean-up of a run that `idd-verify` ended at the probe SHALL pass its own run id with `--finish yes`, so that the record and the unattended marker go in one command under that lock, and on exit 4 neither is removed.

The clean-up of Phase 6 of a run that names its issue SHALL be one command as well (#620): `reset` with the run id that Step 0.7 printed, `--finish yes` and `--keep-stopped yes`, after the report and the Action items. The two options SHALL be allowed together: the gate's answer and the unattended marker go, and the run state and the result of a run that stopped without a merge or a push stay. A run that another one replaced therefore removes nothing of that other run, the marker included; when the record is gone (a person ran `reset`), the marker goes. Where the state folder does not exist, `reset --finish yes` SHALL still clear a marker that is in the git directory, and SHALL make no state folder; when the folder is there by the time the marker would go, another run made it, and `reset` SHALL remove nothing and exit 4.

A meeting run SHALL clean up with that same command. The run id SHALL be left out only when Step 0.7 ran and printed none. A run that stops before Step 0.7 (Step 0.5.1 found existing work, for one) has no record, and the files of that issue are another run's: it SHALL NOT call `reset`, in Phase 6 or as an abort duty, and SHALL clear the marker with `clear_unattended` only when it wrote one in Step 0.5.

#### Scenario: Another run took the issue over

- **GIVEN** a second `/idd-all` on the same issue and clone wrote a run state of its own
- **WHEN** the first run stops and cleans up
- **THEN** the second run's record is untouched

##### Example: who may remove the run state

| `--run-id` | Record on disk | Result |
| --- | --- | --- |
| another run's | there | stays, exit 4 |
| this run's | there | removed, exit 0 |
| this run's | none | exit 0 |
| this run's, and another run takes the issue over after the first look | the other run's | stays with its marker, exit 4 |

#### Scenario: Phase 6 cleans up in one command

- **WHEN** Phase 6 of a run that names issue 7 has printed its report and its Action items
- **THEN** it cleans up with `close-stage.py reset --run-id <its run id> --finish yes --keep-stopped yes` and with nothing else

##### Example: what the clean-up of Phase 6 leaves

| the run | exit | run state and result | gate's answer and marker |
| --- | --- | --- | --- |
| stopped at CI, nothing merged | 0 | stay | removed |
| merged | 0 | removed | removed |
| replaced by another `/idd-all` | 4 | those of the other run stay | stay |
| its record removed by a person | 0 | none | removed |
| no state folder, the marker in the git directory | 0 | none | removed, and no state folder is made |
| no state folder at the first look, and another `/idd-all` makes one with its run and its marker before the marker goes | 4 | those of the other run stay | the marker of the other run stays |

- **GIVEN** a clone in the state of the row, with a marker and, where there is a state folder at the start, a gate's answer
- **WHEN** the clean-up runs with the run id that Step 0.7 printed (in the row before the last no run id was printed, and none is given; in the last row either way)
- **THEN** the outcome is that of the row

#### Scenario: A run stops before it has a record

- **WHEN** a run that names issue 7 stops before Step 0.7
- **THEN** it removes no run state, result or gate's answer of that issue, and leaves no marker of its own

##### Example: the clean-up of a run that never reached Step 0.7

- **GIVEN** the run state and the gate's answer that another run of issue 7 left in the state folder, and the marker that this run wrote in Step 0.5
- **WHEN** the command runs that the clean-up of Phase 6 gives for a run that stopped before Step 0.7
- **THEN** the marker is gone, and the run state and the gate's answer are as they were


<!-- @trace
source: idd-634-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/lib/verifyhistory.py
  - plugins/issue-driven-dev/scripts/plugin-dirs.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/verify-round.py
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/reviewrules.py
tests:
  - plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh
  - plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh
-->

---
### Requirement: A run that never merges stops when no Blocking finding is left

For a run with `--review` or `--in-chain` and without a stop mode, `next` SHALL answer `stop` with `merge: false` when the newest verify round is `not_clean` with 0 Blocking findings, whatever the round number, and SHALL record no fix answer. The reason SHALL say that such a run fixes Blocking findings only. The `to_fix` count of every round of such a run SHALL be its Blocking count. A round whose report could not be read SHALL keep the rounds that are left.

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

<!-- @trace
source: idd-654-next-review-run
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: A verify report is found by the first line a person sees

When the close stage looks for this run's verify report, it SHALL skip blank lines and lines that hold one whole HTML comment at the start of a comment, and SHALL read the next line as its opening line. The newest comment by the session account since the run began that has a verify heading as its opening line, or a `## Verify: #<N>` heading further down outside a code fence, SHALL be the one judged; an older report SHALL NOT be judged in its place. When the opening line of that comment is not `## Verify: #<N>`, the gate SHALL report `unparseable` and the reason SHALL say that the report does not open with that heading, not that there is no report. The count of rounds does not change: a reading without a readable report is still a round.

#### Scenario: A report that opens with the marker of IDD comments

- **GIVEN** a clean report whose first line is `<!-- idd:comment type=verify -->` and whose second line is `## Verify: #7`
- **WHEN** the gate looks for the report
- **THEN** it judges that report

##### Example: which comment is the verify report by its opening lines

| Newest comment by the session account | Older report | Result |
| --- | --- | --- |
| the marker line, then the heading, PASS | none | merged |
| two HTML comments, then the heading, PASS | none | merged |
| a sentence, then the heading | none | stopped: does not open with the heading |
| a sentence, then the heading, FAIL | PASS | stopped: does not open with the heading |
| the marker line, then the heading, FAIL | PASS | stopped: the verdict is FAIL |
| `## 🔍 Verify: #7`, FAIL | PASS | stopped: not the expected heading |
| the heading only inside a code fence | PASS | merged |

<!-- @trace
source: idd-790-report-opening-line
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: The close stage works on the clone it is given

No process that `close-stage.py` starts SHALL get a variable of the caller that makes git use another repository than the directory it is given. The list is closed: `GIT_DIR`, `GIT_WORK_TREE`, `GIT_COMMON_DIR`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`, `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_NAMESPACE`, `GIT_PREFIX`. The stage SHALL read, merge for and clean up the repository of `--cwd`, and SHALL leave the one those variables name as it was.

#### Scenario: A named run started where GIT_DIR is set

- **GIVEN** a shell whose `GIT_DIR` names another repository
- **WHEN** the close stage merges the run's pull request and deletes its branch
- **THEN** every read and write is made in the repository of `--cwd`

##### Example: the caller's git location variables

| Variables set to another repository | Repository the stage works on | The other repository |
| --- | --- | --- |
| `GIT_DIR`, `GIT_WORK_TREE`, `GIT_COMMON_DIR`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY` | `--cwd` | unchanged |

<!-- @trace
source: idd-675-git-location
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/ghread.py
  - plugins/issue-driven-dev/scripts/lib/reststate.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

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


<!-- @trace
source: idd-517-one-close-stage
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/close-stage-rerun.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: A finding that needs a maintainer's decision stops the run

The Action column of a Findings table SHALL accept a fifth value, `Needs decision`: a finding that stands and whose fix would change the scope a Decision lists or the limit it accepts. A report with such a row SHALL NOT be clean: its verdict is FAIL, its verdict line states how many there are, and a PASS verdict or a missing count SHALL make it `unparseable`. The gate SHALL report the count and, for each row, its number and what it says.

When the newest round has such a row, `next` SHALL answer `stop` with `merge: false`, with or without a stop mode and whatever round it is, and the reason SHALL name the rows. `idd-all` SHALL make no further fix pass, SHALL open the pull request as for any round that is not clean (a security vulnerability among the Blocking or Needs decision rows aborts instead), and SHALL list each row among the action items of the run report. The close stage SHALL NOT merge on such a report. After the maintainer's Decision comment a new `/idd-all` run goes on with the issue and counts its rounds from one.

#### Scenario: Verify finds that the change is wider than the Decision

- **GIVEN** an unattended run whose first verify round has one `Needs decision` row
- **WHEN** `next` is asked
- **THEN** the run stops, the pull request is open and not merged, and the report lists the row as an action item

##### Example: a Needs decision row in the verify gate

| Verdict line | Row | Status |
| --- | --- | --- |
| FAIL, states 1 needs decision | in the Findings table | not_clean |
| PASS, states 1 needs decision | in the Findings table | unparseable |
| FAIL, does not state it | in the Findings table | unparseable |
| FAIL | a line outside the table starts with the words | unparseable |

##### Example: next when a finding needs a decision

| Stop mode | Round | `decision` | `merge` |
| --- | --- | --- | --- |
| none | 1 of 2 | stop | false |
| `early` | 1 | stop | false |
| `exhaustive-blocking` | 1 | stop | false |
| `exhaustive-all` | 1 | stop | false |

<!-- @trace
source: idd-676-needs-decision
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/scripts/verify-round.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
tests:
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/needs-decision-pass.html
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/needs-decision-unstated.html
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/needs-decision-prose.md
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/needs-decision-pass.md
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/needs-decision-prose.html
  - plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/needs-decision.md
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/needs-decision-unstated.md
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/needs-decision.html
-->

---
### Requirement: Commits whose changes are already on the default branch do not stop the merge

On the PR path a commit of the reviewed range that does not reference the issue SHALL NOT stop the close stage when one of these holds. The list is closed.

1. It is a merge commit and every parent after its first is already an ancestor of the default branch: the branch was updated from it.
2. None of the paths it changed against its first parent differs between the default branch and the PR head: the commit brings nothing into the squash. This is the work of another issue that was merged by its own pull request.

The paths are those that differ between the two trees, a submodule whose commit differs included, whatever the clone's git configuration says. Any other commit that does not reference the issue SHALL stop the close stage. When its change cannot be told apart from this issue's (both changed the same file), it counts as another's. The stop SHALL name those commits, and SHALL name separately the ones it did not count; a merge SHALL put the latter in its result as `commits_on_default`. The scan for close keywords SHALL read the messages of every commit, these included. The direct-commit path pushes the commits themselves, so there every commit SHALL reference the issue.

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
| a commit of #8 that moves a submodule, with `diff.ignoreSubmodules` set to `all` | stopped |
| a merge of a branch that is not on `main` | stopped |
| a merge of `main` whose message has a close keyword | stopped: guardrail 3 |


<!-- @trace
source: idd-589-compare-trees
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/references/close-stage-rerun.md
  - plugins/issue-driven-dev/scripts/close-stage.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: A round names the run it belongs to

`close-stage.py init` SHALL print the run's `run_id` on a line `run_id: <id>`. `gate` and `next` SHALL take `--run-id`, and `idd-all` SHALL pass the value `init` printed to every gate and `next` call of Phase 4; it SHALL NOT read it back from the run state, which can be another run's by then. The comparison and what follows from it SHALL go by one read of the record. When the record on disk has another `run_id`, or there is no record, both SHALL answer as for a replaced run (`replaced: true`; `next` with `decided: false` and no merge), SHALL record nothing, and SHALL leave the gate's answer file as it is. Without `--run-id` they read for the record that is there, as before.

#### Scenario: Another run starts between two rounds

- **GIVEN** a run that finished its first round, and another `/idd-all` that then recorded the same issue
- **WHEN** the first run's second gate runs with its own `run_id`
- **THEN** it answers `replaced`, the first run stops, and the record of the second run has no round of the first

##### Example: a round that names its run

| `--run-id` | Record on disk | gate | next |
| --- | --- | --- | --- |
| the run's own | the run's own | judged and recorded | decides |
| another id | the run's own | `replaced`, nothing recorded, answer file kept | stop, undecided, `replaced` |
| the run's own | replaced by another run's right after the first look | `replaced` | stop, undecided, `replaced` |
| the run's own | none | `replaced` | stop, undecided, `replaced` |
| not 16 hex digits | any | usage error | usage error |


<!-- @trace
source: idd-618-one-read
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/close-stage-rerun.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: A direct push does not go past the rules of the default branch

Before it pushes on the direct-commit path, the close stage SHALL read the rules that apply to the default branch (`repos/<repo>/rules/branches/<branch>`) and, when GitHub says the branch is protected, its classic protection. It SHALL stop at verified, push nothing and name the rule when one is there that a push of reviewed commits can go past. Only the rule types `creation`, `deletion` and `non_fast_forward` do not stop it (a closed list); a type it does not know does. Of the classic protection, `required_status_checks`, `required_pull_request_reviews`, `restrictions`, `required_signatures`, `required_linear_history` and `lock_branch` stop it when they are on. Every page of the rules SHALL be read, and both SHALL be read again as the last check before the push. An answer it cannot read, a later page included, SHALL stop it, with two exceptions: GitHub's answer that the plan of the repository has no rules, and, for the classic protection, that the branch has none.

#### Scenario: An admin's run on a branch that requires pull requests

- **GIVEN** a direct-commit run by an admin, and a ruleset on the default branch that requires a pull request
- **WHEN** the close stage runs with every other check passing
- **THEN** nothing is pushed, and the report names the rule

##### Example: a direct push and the rules of the default branch

| Rules | Classic protection | Result |
| --- | --- | --- |
| none | not protected | pushed |
| `pull_request` | not protected | stopped |
| `deletion`, `required_status_checks` | not protected | stopped |
| a type not known | not protected | stopped |
| `deletion`, `non_fast_forward` | not protected | pushed |
| not a list, or GitHub gave an error | not protected | stopped: could not read |
| `pull_request` on the second page | not protected | stopped |
| the second page cannot be read | not protected | stopped: could not read |
| `pull_request`, set while local CI ran | not protected | stopped |
| the plan has no rules | not protected | pushed |
| none | `required_pull_request_reviews`, or `required_status_checks` | stopped |
| none | only `enforce_admins` | pushed |
| none | protected, and it cannot be read | stopped: could not read |
| none | protected, and GitHub says it has no classic protection | pushed |


<!-- @trace
source: idd-464-rules-read-in-full
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/close-stage-rerun.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: The close keyword scan reads emphasis and www addresses

The scan for a close keyword next to an issue reference, in commit messages, the squash message and the text `pr-check` reads, SHALL also find a keyword or a reference with emphasis marks (`*`, `_`) around it, and an issue or pull request address on `www.github.com`.

#### Scenario: A commit body with a bold keyword

- **GIVEN** a commit of the branch whose body has `**fixes** #5`
- **WHEN** the guardrails run
- **THEN** the close stage stops at guardrail 3

##### Example: forms of a close keyword

| Text | Found |
| --- | --- |
| `**fixes** #5` | yes |
| `__Closes__: #5` | yes |
| `*resolved* **#5**` | yes |
| `fixes https://www.github.com/o/r/issues/5` | yes |


<!-- @trace
source: idd-484-trap-forms
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/lib/ghread.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: The close stage says why there is no pull request

`pr-check` SHALL leave its answer in the run-state record of the issue when it is given the issue. When the close stage finds no open pull request and that answer is `ask`, its reason SHALL include the one `pr-check` gave. A later answer `open` replaces it. A record that cannot be written SHALL NOT change the answer of `pr-check`.

#### Scenario: A body that mentions an account

- **GIVEN** an unattended run that opened no pull request because the body mentions an account
- **WHEN** the close stage runs
- **THEN** its reason says that no pull request was found and that `pr-check` asked first, and why

##### Example: no pull request, and why

| Last `pr-check` | Reason |
| --- | --- |
| none | found 0 |
| `ask` | found 0, and why `pr-check` asked |
| `ask`, then `open` | found 0 |

<!-- @trace
source: idd-484-trap-forms
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/lib/ghread.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: A person can merge a verify round by a recorded decision

`close-stage.py run --accept-report <comment id> --max-severity LOW|MEDIUM` SHALL merge the pull request of a run whose newest verify round the close stage would refuse, because a person decided to. `idd-all` SHALL use it only when the person said in the conversation that this report is to be merged.

It SHALL set aside these rules and no other (a closed list): the answer of the verify loop for that round (the stop mode's answer, or without a stop mode the clean verdict and the two-round limit); the rule that a report `next` answered with fix is not merged; the complete coverage line; and, only when the decision names it, the gap of the cross-model seat whose quota was used up (requirement "A decision can merge a round without the cross-model seat").

It SHALL stop when any of these holds: an unattended run is going on in the clone, or whether one is cannot be told; the path is not `PR`, or the issue is one of a rest run; no Decision comment (as requirement "The close stage merges only runs whose intent was confirmed" recognises one) was posted after the report, or the newest one does not approve this merge (next paragraph) or is by an account that cannot decide; the report is not the newest one of this run, is not the last round of the record or cannot be read; a finding of any Action has a severity above the limit, or none that reads. Every other check of the close stage SHALL stand, among them Rejected and Needs decision findings, a verify that is degraded in any other way, the reviewers line, CI, close keywords and other people's involvement.

A Decision comment approves the merge when all of these hold (a closed list): it was not edited after it was posted and is not hidden; its `> **Original**` quote holds words of the person; exactly one line of it opens with bold `Merge decision`, stands on its own, and reads `Merge decision: merge verify report <report> of commit <commit>`, with nothing after it but, for a round without the cross-model seat, ` without the cross-model seat (its quota was used up)`; `<report>` is the id or the address of the report; and `<commit>` is the full commit to be merged. A later Decision comment without that line takes the approval back. The newest Decision comment SHALL be by an account that can decide: the account of a person (type `User`, never a GitHub App), which either may write to the repository (`author_association` `OWNER`, `MEMBER` or `COLLABORATOR`) or is the account the run uses. When it is by any other account the close stage SHALL stop, and an approval before it SHALL NOT stand. `close-stage.py approval-line` SHALL print the line for a report, with the commit the report reviewed, and `idd-comment` SHALL put it into a decision only with `--approve-merge`; the quote SHALL be what the person said, never words an agent made up for them. The close stage SHALL read the approval when it starts and again right before the merge, and SHALL stop when the second reading does not hold or is not the same decision.

The result SHALL carry `merged_by_decision` with the report, the decision, the limit and the rules that were set aside for this merge, and the squash message SHALL say the same.

#### Scenario: A verify loop that does not settle

- **GIVEN** a run whose newest report has one MEDIUM Blocking finding, and a Decision comment after it that records the maintainer's word to merge
- **WHEN** the close stage runs with `--accept-report` for that report and `--max-severity MEDIUM`
- **THEN** the reviewed commit is merged, and the squash message names the decision and the rules set aside

##### Example: which Decision comment approves the merge

| Newest Decision after the report | Result |
| --- | --- |
| names the report by id, the full commit and the merge, quotes the person | merged |
| the same, with the report's address | merged |
| no `Merge decision` line | stopped |
| another report, another commit, or a short commit | stopped |
| an empty quote | stopped |
| two `Merge decision` lines | stopped |
| edited after it was posted, before the stage or during the CI wait | stopped |
| deleted during the CI wait | stopped |
| a later Decision without the line, before the stage or during the CI wait | stopped |

##### Example: whose Decision approves the merge

| Account of the newest Decision | Type | Association | Result |
| --- | --- | --- | --- |
| another one | User | MEMBER or COLLABORATOR | can decide |
| the account of the run | User | any | can decide |
| another one | User | CONTRIBUTOR, NONE or not readable | stopped |
| any, also the account of the run | Bot, or not readable | any | stopped |
| a GitHub App, after an approval by a person | Bot | NONE | stopped |

##### Example: merging a round by the maintainer's decision

| Newest report | Flags | Result |
| --- | --- | --- |
| one MEDIUM Blocking, `next` said fix | none | stopped: the fix answer |
| one MEDIUM Blocking, `next` said fix | limit MEDIUM | merged, two rules set aside |
| one MEDIUM Blocking, stop mode `exhaustive-blocking` | limit MEDIUM | merged |
| one MEDIUM Blocking | limit LOW | stopped: above LOW |
| one HIGH Blocking | limit MEDIUM | stopped: above MEDIUM |
| one MEDIUM Blocking and one Rejected | limit MEDIUM | stopped: Rejected |
| coverage 1 / 2 | limit MEDIUM | merged |
| reviewers 5 / 6, and the decision does not name the cross-model seat | limit MEDIUM | stopped: degraded |
| an older report is named | limit MEDIUM | stopped: not the newest |
| no Decision after it | limit MEDIUM | stopped |
| the local CI gate fails | limit MEDIUM | stopped: guardrail 2 |
| the unattended marker is set | limit MEDIUM | stopped |
| any | limit HIGH, or no limit | usage error |


<!-- @trace
source: idd-641-approval-names-the-report
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/close-stage-rerun.md
  - plugins/issue-driven-dev/scripts/close-stage.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
-->

---
### Requirement: A missing or unknown answer does not let a merge through

The close stage and the verify gate SHALL NOT take an answer that is missing, or that they do not know, for one that lets a merge go on. This covers at least the cases of the table below. An event on the issue or the pull request whose time does not read SHALL count as one that happened during the run. A comment by another account that was edited during the run SHALL be taken for the run's own rewrite of the dashboard only when it opens with the dashboard marker and the session account is its last editor. The default branch the run recorded SHALL be the repository's default branch; otherwise the stage stops. A bot's edit of the issue body SHALL NOT stop the stage, like a bot's comment.

#### Scenario: GitHub answers without the field that was asked for

- **GIVEN** a clean report
- **WHEN** GitHub's answer about whether the report is hidden holds no comment
- **THEN** the close stage does not merge, and says that it could not tell

##### Example: answers the close stage does not take for a yes

| What it meets | Result |
| --- | --- |
| no comment in the answer about a hidden report | stopped |
| no repository in the answer about a merge queue | stopped |
| a remote check in a state other than pass, skipping, pending, fail and cancel | stopped, names the check |
| the recorded default branch is `main`, the repository's is `trunk` | stopped |
| a teammate's comment whose time does not read | stopped |
| a teammate's dashboard comment, edited last by the session account | not stopped |
| a teammate's dashboard comment, edited last by the teammate | stopped |
| an older comment that only quotes the dashboard marker, edited during the run | stopped |
| the issue text edited by a bot during the run | not stopped |
| a publishing workflow in both trees | stopped, names it once |

<!-- @trace
source: idd-481-no-answer-is-no-yes
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/lib/ghread.py
  - plugins/issue-driven-dev/scripts/lib/rendered.py
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/intent.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/raw-row-lowercase.md
  - plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/run_parallel.py
  - plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/coverage-zero.md
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/br-in-emphasis.md
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/coverage-zero.html
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/raw-row-lowercase.html
  - plugins/issue-driven-dev/scripts/tests/verify-gate/fixtures/br-in-emphasis.html
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: A changelog entry that a merge put below a released version is named

After `scripts/catch-up.sh` merged the default branch, it SHALL look at each `CHANGELOG.md` of the repository, in any folder, that the merged tree and the merged commit both have. When the merged file has more lines than the file of the merged commit in one place, and a line with text there stands below a level-two heading that is a version number and that the merged commit already has, the helper SHALL print one more line after the one of the merge: `→ Changelog: <path> line <n> is below [<version>]`, with what to do. It SHALL print at most one such line for a file, with every such place in it, separated by commas. A place where the merged file only has lines more is named by its first line with text. A place where it also has other lines instead of those of the merged commit is named by all of its lines with text, `lines <n>-<m> are below [<version>]`, and the line SHALL say that a range can also hold text the branch only corrected: git does not tell the new entry from it. A git setting of the user that joins the hunks of a diff SHALL NOT change the line that is named. The line is advice: the helper SHALL NOT change a file, and the word of the merge and the exit code SHALL stay as they are. When git or awk fails here, nothing more SHALL be printed.

When that line is printed, `idd-all` SHALL move the entry back to `[Unreleased]` and commit it before it runs the CI gate and the verify round, unless the entry belongs to that version.

#### Scenario: the default branch was released during the run

- **GIVEN** the branch of #7 added an entry below `## [Unreleased]`, and the default branch then turned that section into `## [0.3.0]` below a new, empty `## [Unreleased]`
- **WHEN** `catch-up.sh` merges the default branch before the verify round
- **THEN** git reports no conflict, the entry stands below `## [0.3.0]`, and a line names the file, the line and the version

##### Example: an entry of the changelog after the merge

| The branch | What landed on the default branch | Line about the changelog |
| --- | --- | --- |
| added an entry to `CHANGELOG.md` | the release of 0.3.0 | `CHANGELOG.md line 10 is below [0.3.0]` |
| added an entry to `pkg/CHANGELOG.md` | the release of 0.3.0 | `pkg/CHANGELOG.md line 10 is below [0.3.0]` |
| added an empty line and an entry of two lines | the release of 0.3.0 | `CHANGELOG.md line 11 is below [0.3.0]` |
| corrected `old fix` and added an entry below `[0.2.0]`, with `diff.interHunkContext` set to 20 | the release of 0.3.0 | `CHANGELOG.md line 14 is below [0.2.0]` |
| corrected `old fix` and added an entry directly below it, or directly above it | the release of 0.3.0 | `CHANGELOG.md lines 9-10 are below [0.3.0]` |
| made `old fix` one line longer and added an empty line and an entry below `[0.2.0]` | the release of 0.3.0 | `CHANGELOG.md lines 9-10 are below [0.3.0], line 16 is below [0.2.0]` |
| added an entry to `CHANGELOG.md` | another file | none |
| did not touch `CHANGELOG.md` | the release of 0.3.0 | none |
| corrected a word below a released version | another file | none |
| added the heading of a version of its own | another file | none |
| is in a repository without a `CHANGELOG.md` | another file | none |

---
### Requirement: The untracked IDD configuration does not stop the branch setup

The clean-tree check of the branch setup of a PR-path run SHALL NOT count a `.claude/.idd/local.json` that git does not track, at the top of the repository or in a folder of it: the CI gate asks the user to write that file and takes no tracked one. Neither SHALL it count files that git does not track below `.claude/.idd/attachments/issue-<n>/`, where IDD keeps what a diagnosis downloaded: a meeting run without a branch commits them nowhere. It SHALL count such a file when git tracks it and it was changed, or when it was added to the index, and SHALL count every other file as before. The run SHALL NOT change, move or ignore the configuration file.

The line after the unwind of a meeting run that says that the next PR-mode run will stop SHALL be printed only for what this check counts.

#### Scenario: The user has just configured the local CI gate

- **GIVEN** a repository that has no ignore rule for `.claude/.idd/`, on the default branch, where the user wrote `ci.command` into `.claude/.idd/local.json` as the CI gate said
- **WHEN** `/idd-all #7` runs there in PR mode
- **THEN** the branch of #7 is made, and the file is as it was and still untracked

##### Example: what the clean check of the branch setup counts

| In the working tree | The branch setup |
| --- | --- |
| an untracked `.claude/.idd/local.json` | makes the branch |
| an untracked `pkg é/.claude/.idd/local.json` | makes the branch |
| an untracked `.claude/.idd/local.json` and an untracked `note.txt` | stops, no branch |
| a tracked `.claude/.idd/local.json` that was changed | stops, no branch |
| a new `.claude/.idd/local.json` in the index | stops, no branch |
| an untracked `.claude/.idd/local.json.example` | stops, no branch |
| an untracked `x.claude/.idd/local.json` | stops, no branch |
| untracked `_manifest.json` and `a é.pdf` in `.claude/.idd/attachments/issue-7/` | makes the branch |
| that `_manifest.json` and an untracked `note.txt` | stops, no branch |
| that `_manifest.json`, tracked, that was changed | stops, no branch |
| an untracked `.claude/.idd/attachments/other/note.txt` | stops, no branch |

---
### Requirement: The way to go on behind a pull request that waits is written down

`references/pr-flow.md` SHALL say how an issue #N is worked on when it builds on the verified pull request of another issue #M that cannot be merged yet: its branch starts at the branch of #M and the commit it starts at is kept; the work stops after the implementation; after the merge of #M the commits of #M are taken out with `git rebase --onto`, from the commit that was kept; and the work goes on from verify. It SHALL say that before that rebase there is no verify, no push, no pull request and no `/idd-all #N`, because each of them measures from the default branch, and that a Claude Code cloud session cannot do this.

`idd-all` SHALL point at that section where it says why a branch starts at the default branch. It SHALL NOT stack a branch on another one itself: the branch setup, the range of verify and the check that every commit cites the issue stay as they are.

#### Scenario: the next issue depends on a pull request that waits

- **GIVEN** the pull request of #5 is verified and waits, and #7 is implemented on a branch that starts at the branch of #5
- **WHEN** #5 gets one more commit and is merged as one commit, another pull request lands, and the commands of the section are run in order
- **THEN** the branch of #7 holds only the commits of #7 on top of the default branch, and nothing of #7 was pushed on the way

##### Example: the commands of the section, in order

| After | Commits of the branch of #7 that the default branch does not have | Files they change |
| --- | --- | --- |
| the merge of #5, before the rebase | `fix: first (#5)`, `fix: second (#7)`, `test: second (#7)` | `first`, `second` |
| the rebase | `fix: second (#7)`, `test: second (#7)` | `second` |

---
### Requirement: init says when it could not write the run state

When `close-stage.py init` cannot make the state folder, cannot write the run state of the issue, or cannot take the lock it writes it under, it SHALL exit with code 3, print a line on stderr that begins with `close-stage: init failed:` and gives the cause, print no `run_id` and no traceback, and leave no temporary file (#620). The run then goes on without a run state, and its close stage stops at verified (`idd-all` Step 0.7).

#### Scenario: the run state cannot be written

- **WHEN** `init` runs with valid arguments and the file cannot be moved into place, or the lock file cannot be opened
- **THEN** it exits 3 and says so

##### Example: what init says when it cannot write

| the state folder | exit | stderr |
| --- | --- | --- |
| a symbolic link at the place of the lock file of issue 7 | 3 | holds `init failed`, no traceback |
| a folder at the place of the run state of issue 7 | 3 | holds `init failed`, no traceback; stdout holds no `run_id` |
| no state folder, and `.claude` without write permission, for an account that is not root | 3 | holds `init failed`, no traceback |

- **GIVEN** the state folder of the row
- **WHEN** `init` runs for issue 7
- **THEN** the outcome is that of the row

---
### Requirement: reset, init and delete-branch act on the result as it is under the lock of the issue

The lock of an issue is the exclusive lock on the file `idd-all-run-<N>.lock` in the state folder of the run (#602). Two sessions that work on the same named issue in one folder have no other lock between them. `close-stage.py reset` and `init`, which remove the result file of an issue, and `close-stage.py delete-branch`, which writes into it, SHALL decide that from the file as they read it while they hold this lock (#761); a look taken before is only a reason to go on.

`reset` SHALL decide again under the lock which files it removes, by the rule it used before: a result that may record a merge, one that another session closes, and one of a push that is not settled are kept with the run they go with. When the lock cannot be taken and the issue is not one of a rest run, `reset` goes on without it, as before, and decides right before it removes.

`init` SHALL decide again under the lock whether it may replace the run that is there, by the same rule, and SHALL write its run and remove the result while it holds that lock. When the result has to stay, it SHALL write nothing and exit 3, as when its first look finds that.

`delete-branch` SHALL read the result again and write `branch_cleanup` into it under the lock, before it deletes a branch and at its end. When the result is no longer the merged one of its run, or the lock cannot be opened, it SHALL write nothing, and SHALL keep a branch whose coming deletion it could not record.

#### Scenario: another command writes the result meanwhile

- **WHEN** a command has read the result of an issue, and another one writes a result there before the first holds the lock of the issue
- **THEN** the first one acts on the result that is there when it holds the lock

##### Example: the result changes while a command waits for the lock of the issue

| the command | the result it read first | what another command writes before the command has the lock | outcome |
| --- | --- | --- | --- |
| `reset --finish yes` | a stop without a merge call | `merge_attempted` true | exits 0, says that the result may record a merge, and keeps the result and the run |
| `init` | a stop without a merge call | `merge_attempted` true | exits 3, says that the result may record a merge, prints no `run_id`, and keeps the result, the run and the gate's answer |
| `delete-branch` | the merged one of its run | a result with another `run_id` | keeps the branch on origin and the local one, says that the result changed, and leaves the result as it was written |

- **GIVEN** a run of issue #7 at `--cwd` with the result of the second column
- **WHEN** the command runs, and the other command writes as the third column says
- **THEN** the outcome is that of the row

---
### Requirement: A run that names its issue goes on from a diagnosis that still holds

At the start of Phase 2, `/idd-all #N` SHALL run `scripts/diagnosis-resume.py check` and SHALL leave out `idd-diagnose` only when it exits 0. On every other exit code it SHALL run `idd-diagnose`, as before. The check SHALL exit 0 only when all of these hold; what does not hold, cannot be read or cannot be told apart SHALL mean that the issue is diagnosed again:

1. the newest Diagnosis by an author who counts (capability `actionability-gate`, one rule decides which comment is the Diagnosis) carries exactly one stamp, `<!-- idd:diagnosed-body sha256=… -->`, outside any code block;
2. it is of a meeting, or its Complexity names a tier;
3. its `### Type` is the one `idd-diagnose` would write from the labels and the body as they are now (`issue-labels.py type-signals`; a `meeting` of the body only when the author of the issue is `OWNER`, `MEMBER` or `COLLABORATOR`; without any signal, any type but `meeting`), and the labels are not of two types;
4. the digest of the stamp is the one of the issue body as it is now, without its `## Current Status` block but with the mark that says that something else than `idd-update` changed an earlier one (capability `append-vs-modify-discipline`); for a body `idd-update` does not write, all of it is compared;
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

---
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

---
### Requirement: The branch name of an issue is made and judged in one place

The branch name of an issue SHALL be made by `scripts/lib/branchname.py` from the number and the title, and by nothing else: `idd/<N>-<slug>`, where the slug is the title in lower case with every run of characters other than ASCII letters and digits turned into one `-`, at most 40 characters, without a `-` at either end; and `idd/<N>`, without a `-`, when nothing of the title is left. The branch setup of `idd-all`, `idd-implement`, the branch naming of `references/pr-flow.md`, and the slugs of `idd-all-chain` and `idd-worktree.sh` SHALL use it. A blank title is one that was lost on the way, since GitHub has no issue without a title: no name SHALL be made from it, and the caller SHALL stop before a branch is made. `idd-worktree.sh` works without a title too (gh is not available, for example) and then uses the bare form; a blank title is no title there, and a blank `--slug` stops it (capability `idd-worktree-isolation`).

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

---
### Requirement: A stop in a linked worktree says how to go on

When `scripts/spec-preflight-early.sh` stops on `linked-worktree` (exit 3), it SHALL print, after its `→ Spec preflight:` line, lines that begin with `→` and say:

1. the command that makes a standalone clone, ready to run: `python3 <path of idd-clone.py> create <N> --repo-root <the worktree>`, every path quoted for the shell where it needs it. `<N>` is the lowest of the issue numbers it was given, because one clone serves the whole call;
2. where that clone goes, and how to put it elsewhere: `--dir`, with a place inside the worktree as the example, and that such a clone goes with the worktree. When the issue has a clone already, the line SHALL name it and say that the command prints that one again; when its recorded clone is not there now, it SHALL say so. No other place is offered then;
3. how to run again: the same command, with the flags that were used and `--cwd <the folder the command prints>`.

Without an issue number (a run from scratch) the command SHALL carry `<N>` and a line before it SHALL say to file the issue first. Where no main working tree can be found, one line SHALL say so, and no command SHALL be printed.

The helper SHALL NOT make the clone, and neither SHALL an unattended run of `idd-all`: the usual place is in the main folder, and a run cannot see that it was told not to write there. `idd-all` and `idd-all-chain` SHALL pass all the lines on. No other stop, and no answer that goes on, prints these lines.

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

---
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

---
### Requirement: A diagnosis that posted nothing ends the run

When Phase 2 of `idd-all` calls `idd-diagnose`, it SHALL read the address of the newest Diagnosis by an author who counts before the call and again after it, with `diagnosis-resume.py newest`. When there is no other one after the call, or this cannot be read, `idd-all` SHALL end the run of that issue in Phase 2, whatever `idd-diagnose` printed: it SHALL NOT evaluate the actionability gate, which would read the old Diagnosis, SHALL NOT route on it, and SHALL report the reason `idd-diagnose` gave. A value the shell lost SHALL NOT cost a diagnosis: when `diagnosis-resume.py check` says that its arguments are wrong (exit 2), `idd-all` SHALL put the values back and run the block again before it calls `idd-diagnose`, and without the address of the newest Diagnosis, or the answer that there is none, it SHALL NOT call `idd-diagnose`: it reads the address again and stops when it still cannot. After the call, exit 2 and exit 3 of the second read SHALL lead to one more read, and the report SHALL then say that it cannot be confirmed whether a new Diagnosis exists, not that none was posted. `newest` SHALL NOT need the Markdown parser.

#### Scenario: idd-diagnose refuses on an issue that has an old Diagnosis

- **GIVEN** #7 with a Diagnosis from before its body was changed, and `idd-diagnose` called again
- **WHEN** the call left behind what the row says
- **THEN** the run goes on only when a new Diagnosis is there

##### Example: what idd-diagnose left behind

| Before the call | Posted since | The run |
| --- | --- | --- |
| a Diagnosis | nothing: a clarity row is not answered | ends |
| a Diagnosis | a question | ends |
| a Diagnosis | a Diagnosis by an account that cannot write | ends |
| a Diagnosis | a Diagnosis, also one with the same words | goes on |
| a Diagnosis | the comments cannot be read | ends |
| none | nothing | ends |
| none | a Diagnosis | goes on |

##### Example: what Phase 2 says when it cannot read which Diagnosis is the newest

| When | What went wrong | What the block says |
| --- | --- | --- |
| before the call | the directory, the repository or the number is lost | put the values back and run this block again before any diagnosis |
| before the call | the comments cannot be read | run this block again before any diagnosis |
| after the call | the address from before the call is not filled in | whether there is a new Diagnosis cannot be confirmed |
| after the call | the comments cannot be read | whether there is a new Diagnosis cannot be confirmed |
| after the call | nothing: the newest Diagnosis is the one from before | no new Diagnosis was posted |

---
### Requirement: A continued issue keeps its Spectra change and starts with the open rows

In Phase 3b, after the spec preflight and before discuss, `idd-all` SHALL ask `scripts/spectra-resume.sh` whether the issue already has its change, and SHALL NOT propose a second one. An open or parked change goes on from apply; `idd-all` SHALL first hold it against the Diagnosis of Phase 2 and the decisions after it, and SHALL change what does not agree or is missing in the change before it is applied. When the commits that are not on origin's default branch archived a change of the issue, `spectra-resume.sh` SHALL also print when the newest of them was archived. When this run diagnosed the issue again, when the Diagnosis is newer than that time, or when a maintainer decided something after the Diagnosis or the Verify (the answer to a Needs decision row included), `idd-all` SHALL make what the archived changes do not cover, as the next `idd-<N>-fix<k>` when a requirement changes. It SHALL repair the Blocking and In-scope fix rows of the Verify that Phase 2 printed, SHALL NOT make the archived changes again, and SHALL then go on with the close-out of Step 3b.6, whose Implementation Complete names all changes. When it cannot be told, the run SHALL stop. The propose step SHALL ask for a change named `idd-<N>-…`, by which a later run finds it. In Phase 3a `idd-all` SHALL give `idd-implement` the address of that Verify when it has such a row, and tell it to repair those rows first. A security vulnerability among the rows is not repaired by either.

#### Scenario: a Spectra run was broken off after its change was made

- **GIVEN** #7 on its branch, with a change `idd-7-earlier` that landed long ago
- **WHEN** Phase 3b begins
- **THEN** it does what the row says

##### Example: what Phase 3b does with the change of the branch

| The branch of #7 | Phase 3b |
| --- | --- |
| nothing but the change that landed | discuss and propose |
| an open change `idd-7-login`, parked or not | goes on from apply |
| `idd-7-login` was archived on it | repairs the open rows, then the close-out |
| `idd-7-login` was archived on it and `idd-7-fix2` is open | goes on from apply with `idd-7-fix2` |
| only changes of #70 | discuss and propose |
| two open changes of #7 | stops |
| the list of changes or the default branch cannot be read | stops |

#### Scenario: the Diagnosis asks for more than the change of the branch

- **GIVEN** #7 on its branch, which archived `idd-7-login`
- **WHEN** something is asked for that this change does not hold
- **THEN** it is made before the run goes to verify

##### Example: what Phase 3b does with what is asked for after the change

| The change of the branch | What came after it | Phase 3b |
| --- | --- | --- |
| archived | the body changed, and this run made a new Diagnosis | makes what is not covered as `idd-7-fix1`, then the close-out |
| archived | an earlier run made a new Diagnosis and was broken off | the same |
| archived | a maintainer answered a Needs decision row | the same |
| archived | nothing, and the Verify has a Blocking row | repairs the row, then the close-out |
| open | a new Diagnosis | changes `idd-7-login` to what the Diagnosis asks for, then apply |

---
### Requirement: A run can stop before verify when the Codex quota is used up

The IDD config field `cross_model_quota` SHALL choose what an unattended `idd-all` run does when the probe at its start says that the quota of the cross-model seat is used up: `continue`, the same as no such field, or `stop-before-verify`. Any other value SHALL count as `stop-before-verify`, with a warning. `--accept-no-cross-model` SHALL win over the field for one run. A config file that cannot be read, or is not exactly one JSON object, SHALL end the run in Step 0.2, before anything is recorded, whatever the flag says.

`close-stage.py init` SHALL take the decision once, from `--on-quota` and the probe, and SHALL write it into the run state as `stop_before_verify`: the reason, with the reset time when the answer gave one. Every later step SHALL read it there. `idd-all` SHALL stop with a line that names the lost value, before it records the run, when it has neither of the two values to give. These runs SHALL NOT get it (closed list): an attended run, a sub-run of a chain, a run whose probe was not made (a Claude Code cloud session), and one whose probe says available or cannot tell. A run with `--review` and an issue of a rest run get it as any other.

Before its first verify `idd-all` SHALL read `stop_before_verify` together with the `run_id` of the record. When its own `init` wrote a record and the one there now is another run's, or there is none, it SHALL stop as a replaced run does (scenario "A replaced run stops"): no verify, no push, no pull request, and nothing removed. A value this step needs and no longer has (the issue number, the clone or, when the record says stop, the `run_id` of this run) SHALL end the step with a line that names the value, before any verify or push; it goes on when the value is filled in, and a run that cannot find its `run_id` again SHALL stop as a replaced run does.

A run with `stop_before_verify` SHALL NOT call `idd-verify`, and its Phase 4 SHALL call neither the gate nor `next`; Phase 5 calls both with `--read-only yes`, which records nothing. It SHALL run the local CI gate and, when that and the newest verify report on the issue let it go on (requirement "A run that stopped before verify goes by the newest verify report"), push the branch and open the pull request. The text of the pull request SHALL say that its commits are not verified and why, and SHALL NOT tick the box of verify, whatever the gate reads. Without `--review` and without a stop mode, and when that report and the earlier text of the pull request leave nothing to a person, it SHALL also say that a later rest run may verify them on this branch and merge it, in the words by which a rest run knows such a pull request (requirement "Open pull requests are handled before the issues" of `idd-all-rest`), and that `/idd-all #N` goes on at once after the reset. In every other case, also when whether the run has a stop mode or `--review` cannot be read, it SHALL say instead that the run will not merge it and a person decides, and that `/idd-all #N` with the same flags goes on. It SHALL NOT name `/idd-verify #N --pr P`: after the report of that command no run merges the pull request. The close stage SHALL stop with the same reason before it reads anything from GitHub, unless a person's recorded decision is given (`--accept-report`), which merges only after `close-stage.py gate` recorded the round of the report it is about. The report SHALL have the reason and the reset time under `Stopped:`, with `--review` too, and under `Next:` the ways to go on, in this order: `/idd-all #N` with the same flags, which takes a Diagnosis that still holds as it is and does only what is left of the implementation; `/idd-all rest`, once a person removed the directory an earlier rest run left for the issue and while no working tree of the repository has its branch checked out and the issue has no clone of its own; and, for a person who merges, `/idd-verify #N --pr P`, which makes no new diagnosis or implementation. With the last one it SHALL say that its report is a comment on the pull request, after which neither `/idd-all` nor a rest run merges it, and that a fix made after it is pushed before the pull request is verified again. In a rest run the reason recorded for the issue SHALL also name the pull request and `/idd-all #N`, with `--review` when the run has it. The line that Phase 6 prints when it keeps the record of such a run SHALL NOT say that the close stage can run again for the same commit; it SHALL name the gate and the recorded decision, in this order.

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
| `"stop"` or `null` | no | stop-before-verify, with a warning |
| a config file that is empty, is not JSON, or holds more than one object or a list | no, or yes | nothing: the run ended in Step 0.2 |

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
| the record says stop, and the `run_id` of this run was lost | quota used up | ends with a line that names `RUN_ID`, without a verify or a push |
| the clone was lost, whatever the record says | any | ends with a line that names `CWD`, without a verify or a push |

##### Example: what the pull request says

| Run state | Gate | Text |
| --- | --- | --- |
| `stop_before_verify` | no report | not verified, the reason with the reset time, a later rest run may verify and merge it, `/idd-all #7` goes on at once; the box is not ticked |
| the same, of a run with `--review` or with a stop mode, or whose stop mode cannot be read | no report | not verified, the reason with the reset time, a person decides, `/idd-all #7` with the same flags goes on; the box is not ticked |
| `stop_before_verify` | a clean report turned up | the same as without a report |
| quota used up, set to continue | no report | what the gate says, as before |
| a new run after the reset | clean | what the gate says, as before |

##### Example: what the close stage does

| Run state | Newest report | `close-stage.py run` |
| --- | --- | --- |
| `stop_before_verify` | clean, with the cross-model seat | stops before it reads GitHub, with the reason and the reset time |
| the same, and a person's decision about a report made since | one MEDIUM finding | stops, with `--accept-report` too: no round is recorded |
| the same, after `close-stage.py gate` for the commit of that report | one MEDIUM finding | merges only with `--accept-report` |
| recorded again after the reset, by a new `/idd-all #N` | clean, with the cross-model seat | merges |

##### Example: the ways to go on

| Where | What it names, in this order |
| --- | --- |
| `Next:` of the report, and the field in `references/config-protocol.md` | `/idd-all #N`, `/idd-all rest`, `/idd-verify #N --pr P` |
| the reason of the issue in the total report of a rest run | the pull request and `/idd-all #N` |

### Requirement: A run that stopped before verify goes by the newest verify report

No verify of a run with `stop_before_verify` looks at its commits, so what an earlier verify found SHALL still hold. Before Phase 5 of such a run pushes anything, in a rest run too, it SHALL read the newest verify report on the issue: of whatever run and commit, by the account of the session or by another account that may write to the repository, and read as the close stage reads the report of a round.

It SHALL push nothing, and open or change no pull request, in these cases (closed list): a Blocking, In-scope fix or Needs decision row of that report is a security vulnerability, as Phase 4 judges it; the report has such rows, and whether one of them is a security vulnerability was not answered; the comments, the report, or the open pull requests of the branch cannot be read. It SHALL stop with a line that says which of these it is and, when there is a report, where it is. The commits stay in the clone. An issue without a verify report holds nothing back.

When it pushes, the text of the pull request SHALL leave it to a person, in the words used for a run with `--review`, when that report has a Needs decision or a Rejected row, and when the text of an open pull request of the branch left it to a person before.

#### Scenario: An earlier verify found a security vulnerability

- **GIVEN** a local run of #7 that ended because its verify found a security vulnerability: the report is on the issue, and the commits are only on the branch in the clone
- **WHEN** an unattended `/idd-all #7` takes that branch up again and stops before verify, because the quota is used up
- **THEN** nothing is pushed and no pull request is opened, and the line it stops with names that report

##### Example: what Phase 5 pushes

| Newest verify comment on the issue | Is one of its open rows a security vulnerability? | Phase 5 |
| --- | --- | --- |
| none, or one by an account that may not write to the repository | not asked | pushes |
| a clean report, or one with Follow-up rows only | not asked | pushes |
| a clean report, after an older one with such a row | not asked | pushes |
| a report with a Blocking, an In-scope fix or a Needs decision row | yes | pushes nothing |
| the same | no | pushes |
| the same | no answer, or another word | pushes nothing, and asks |
| a report that was edited, is hidden, has text in front of its heading or has no verdict, or the pointer to a report on a pull request | any | pushes nothing |
| a clean report, and the open pull requests of the branch, or the rights of its author, cannot be read | not asked | pushes nothing |

##### Example: who merges the pull request

| Newest verify report | Text of the open pull request | The new text says |
| --- | --- | --- |
| none, or clean | none, or that a later rest run may go on, or nothing about it | a later rest run may verify and merge it |
| a Needs decision row that is no security vulnerability | any | a person decides |
| a Rejected row | any | a person decides |
| clean | that a person decides | a person decides |
