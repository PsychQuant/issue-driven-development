# meeting-issue-type Specification

## Purpose

TBD - created by archiving change 'reshape-plan-preimpl-tier'. Update Purpose after archive.

## Requirements

### Requirement: meeting is a first-class issue type

The IDD issue-type taxonomy SHALL include `meeting` alongside `bug`, `feature`, `refactor`, and `docs`. `/idd-issue` SHALL accept `meeting` as a valid type value when creating an issue.

#### Scenario: idd-issue accepts the meeting type

- **WHEN** a user creates an issue and selects type `meeting`
- **THEN** `/idd-issue` records the type as `meeting` without falling back to `feature` or rejecting the value


<!-- @trace
source: reshape-plan-preimpl-tier
updated: 2026-07-08
code:
  - plugins/issue-driven-dev/skills/.impeccable/hook.cache.json
-->

---
### Requirement: Diagnose emits a deliberation Strategy for meeting issues

For an issue with `type=meeting`, `/idd-diagnose` SHALL emit a Phase A/B/C deliberation Strategy template (Phase A agenda, Phase B decision points, Phase C action items) instead of the code-centric Files & Changes Strategy. The `meeting` branch SHALL be evaluated FIRST in routing — before the Layer 1 disqualifier, before the Layer V vagueness pre-check (which SHALL short-circuit at Step 3.4 for `type=meeting`), before the Spectra (Layer 2+3) evaluation, before the complexity hard gate, and before Layer P — so a `meeting` issue SHALL NOT be assigned a `Simple`, `Plan`, or `Spectra` complexity verdict by any of them. Evaluating meeting first is required because a meeting's deliberation content would otherwise match the Layer 1 narrative disqualifier and be forced to `Simple`.

#### Scenario: meeting issue gets a Phase A/B/C Strategy

- **WHEN** `/idd-diagnose` runs on an issue with `type=meeting`
- **THEN** the emitted Strategy contains Phase A / Phase B / Phase C deliberation sections and contains no Files & Changes section

#### Scenario: meeting issue bypasses the complexity hard gate

- **WHEN** `/idd-diagnose` reaches Step 3.5 routing for an issue with `type=meeting`
- **THEN** the meeting branch is taken before complexity scoring, so none of Spectra (Layer 2+3), the hard gate, or Layer P assigns a `Simple` / `Plan` / `Spectra` verdict to the issue

#### Scenario: meeting issue skips the Layer V vagueness gate

- **WHEN** `/idd-diagnose` reaches Step 3.4 (Layer V) for an issue with `type=meeting` whose body would otherwise score V1/V4 ≥ 4
- **THEN** Step 3.4 short-circuits without scoring V1/V4 or raising the vagueness AskUserQuestion, and routing proceeds directly to the Step 3.5 meeting branch


<!-- @trace
source: reshape-plan-preimpl-tier
updated: 2026-07-08
code:
  - plugins/issue-driven-dev/skills/.impeccable/hook.cache.json
-->

---
### Requirement: Plan for meeting issues skips the implement chain

For an issue with `type=meeting`, `/idd-plan` SHALL produce a meeting-adapted Plan body and SHALL NOT chain to `/idd-implement`.

#### Scenario: meeting plan does not chain to implement

- **WHEN** `/idd-plan` completes for an issue with `type=meeting`
- **THEN** the Plan body uses the meeting-adapted schema and the skill does not invoke or prompt to invoke `/idd-implement`


<!-- @trace
source: reshape-plan-preimpl-tier
updated: 2026-07-08
code:
  - plugins/issue-driven-dev/skills/.impeccable/hook.cache.json
-->

---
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

---
### Requirement: Diagnose records meeting only from a trusted source

`/idd-diagnose` SHALL record `meeting` under the Diagnosis `### Type` only in two cases: the issue's only IDD type label is `meeting`; or the issue carries no IDD type label, its body's `## Type` declares `meeting`, and the issue's author association is `OWNER`, `MEMBER` or `COLLABORATOR` (the accounts the gate counts as able to write). It SHALL NOT infer `meeting` from the issue's content. When the body declares `meeting` but the author association is outside that set, `/idd-diagnose` SHALL resolve the type as if the body declared no type, and the Diagnosis SHALL say that a maintainer can add the `meeting` label. Two or more IDD type labels SHALL count as no type label. The `### Type` line SHALL begin with the adopted value; a declaration that was not adopted SHALL NOT appear at its start, because the gate reads only the leading word. This rule is carried out by the model that runs `/idd-diagnose`; it governs Diagnoses written under it. `/idd-all` goes on from an earlier Diagnosis only while the body is the one it was made from and its type is still the one the labels and the body give (capability `idd-pr-hitl-modes`); an edited body is diagnosed again, under this rule. So the rule is what keeps an issue author outside that set from switching off the Complexity signal by editing the body.

When the lookup of the author association fails, or its answer does not hold the value, `/idd-diagnose` SHALL look once more and not again. When there is still no value and the type would come from the body's `meeting` — the body declares it and no single type label decides — `/idd-diagnose` SHALL stop, attended or not: it SHALL write no Diagnosis, SHALL run no later step, and its last line SHALL begin with `Diagnose stopped:` and name the issue. The block that looks the author up SHALL carry the issue number and the repository itself; when either was not filled in or has the wrong shape, it SHALL say so, look nothing up and print no `Diagnose stopped:` line, because that is not a failed lookup, and it SHALL be run again with the values. An issue whose type does not depend on the author SHALL be diagnosed as before. When `/idd-diagnose` ends that way, `/idd-all` SHALL end its run of that issue in Phase 2: it SHALL NOT evaluate the actionability gate, SHALL NOT route on a Diagnosis that was already on the issue, and SHALL report the line.

#### Scenario: an outside author's body declaration is not adopted

- **WHEN** an issue with no type label, opened by an author whose association is `NONE` or `CONTRIBUTOR`, declares `meeting` in its body's `## Type`
- **THEN** `/idd-diagnose` does not record `meeting` under `### Type`
- **AND** a later `/idd-all` run on the issue, whether it goes on from that Diagnosis or diagnoses the issue again, still evaluates its Complexity signal

#### Scenario: a maintainer's body declaration is adopted

- **WHEN** an issue with no type label, opened by an author whose association is `OWNER`, declares `meeting` in its body's `## Type`
- **THEN** `/idd-diagnose` records `meeting` under `### Type`

#### Scenario: the meeting label is adopted whoever opened the issue

- **WHEN** an issue opened by an author whose association is `NONE` carries the `meeting` type label
- **THEN** `/idd-diagnose` records `meeting` under `### Type`

#### Scenario: two type labels do not make a meeting

- **WHEN** an issue opened by an author whose association is `NONE` carries both the `bug` and the `meeting` type labels, and its body does not declare a type
- **THEN** `/idd-diagnose` does not record `meeting` under `### Type`
- **AND** the Diagnosis names the conflicting labels

#### Scenario: a rejected declaration does not lead the Type line

- **WHEN** `/idd-diagnose` does not adopt a body's `meeting` declaration
- **THEN** the line under `### Type` does not begin with `meeting`

#### Scenario: the author of a declared meeting cannot be read

- **WHEN** the body of an issue with no type label declares `meeting` and the author association lookup fails twice
- **THEN** `/idd-diagnose` stops and writes no Diagnosis
- **AND** an `/idd-all` run on that issue ends in Phase 2, also when an older Diagnosis with a code tier is on the issue

##### Example: what a failed author lookup does

| First lookup | Second lookup | The issue | `/idd-diagnose` |
| --- | --- | --- | --- |
| fails | fails | body `meeting`, no type label | stops: `Diagnose stopped: author lookup — #7 …` |
| answers without the value | the same | body `meeting`, no type label | stops |
| fails | fails | body `meeting`, labels `bug` and `meeting` | stops: two type labels count as none |
| fails | `MEMBER` | body `meeting`, no type label | goes on, `meeting` is adopted |
| fails | `NONE` | body `meeting`, no type label | goes on, `meeting` is not adopted |
| `NONE` | not made | body `meeting`, no type label | goes on, `meeting` is not adopted |
| fails | fails | body `meeting`, label `bug` | goes on: the label decides |
| fails | fails | the body declares no meeting | goes on |
| not made: the issue number was not filled in | not made | body `meeting`, no type label | the block says which value is wrong, and is run again with it |

---
### Requirement: Meeting Plan advances the phase to planning

`/idd-update` SHALL infer the phase `planning` when the latest phase-bearing comment is a Meeting Plan, identified by a heading that begins with `## Meeting Plan`, using the same tolerant heading match it applies to the other phase headings, and only when its `authorAssociation` is `OWNER`, `MEMBER` or `COLLABORATOR`; a Meeting Plan by another account, or one whose association is not known, SHALL be passed over.

#### Scenario: meeting plan comment moves the phase

- **WHEN** an open `type=meeting` issue has a `## Diagnosis` comment followed by a `## Meeting Plan: Issue #42` comment, both by the owner
- **THEN** `/idd-update` sets the phase to `planning`

---
### Requirement: Meeting closing maps decisions to actions without a TDD verify pass

Closing an issue with `type=meeting` SHALL use a decision-to-action mapping as the closing summary and SHALL NOT require an `/idd-verify` TDD verification pass. `/idd-close` SHALL gate a `type=meeting` issue with a **meeting-specific gate** — NOT the generic code-issue checklist gate / `authoritative_source` resolution. The meeting gate SHALL scan the authoritative meeting deliverable — the approved Meeting Plan's Phase C action items, falling back to the diagnose Strategy deliberation's Phase C when no plan stage ran (when both exist, only the Meeting Plan Phase C is scanned) — and each action item SHALL carry a disposition marker (`[x]` done / `[~]` tracked in a follow-up / `[-]` dropped). A bare undispositioned `- [ ]` action item SHALL block close.

For `/idd-close`, `type=meeting` has one source: the `### Type` of the latest `## Diagnosis` comment written by an account whose association is OWNER, MEMBER or COLLABORATOR, read with `idd_diagnosis_type`. `/idd-close` SHALL read it once for each issue, before its Step 0, and SHALL print the line `close type #N: TYPE=<value>`; every later step that branches on the type SHALL use that line. The labels and the body of the issue SHALL NOT choose the branch. The read has only these four outcomes, and no other is derived from them:

| what is read | what `/idd-close` does |
| --- | --- |
| the latest trusted Diagnosis records `meeting` | the meeting branch: the meeting-specific gate and the decision-to-action summary |
| it records another type, or a `### Type` that is not one of the five types (`unknown`), or there is no trusted Diagnosis (`none`); no label and no body `## Type` line says meeting | the generic flow, from the generic checklist gate on |
| the same, and a `meeting` label or the body `## Type` line says meeting | the generic flow, after one line that states the mismatch and that a meeting close needs a Diagnosis that records meeting; the close goes on |
| the comments cannot be read, the issue number is not a number, or the helper is missing | the close stops with a line that begins `Close stopped: Step 0`; the type is not taken from a label or the body instead |

When the labels and the body cannot be read, the close SHALL follow the Diagnosis and SHALL say that a meeting declaration was not checked. A line this read prints for a person SHALL state what is missing and SHALL NOT tell the person to run a command. The `--retroactive` path runs the same read and uses it only to choose the form of the summary.

#### Scenario: meeting close needs no TDD verify

- **WHEN** an issue with `type=meeting` is closed
- **THEN** the closing summary records each decision mapped to its follow-up action, and no `/idd-verify` TDD pass is required as a precondition of closing

#### Scenario: meeting gate blocks on an undispositioned Phase C action item

- **WHEN** a `type=meeting` issue with an approved Meeting Plan whose Phase C contains a bare `- [ ]` action item (no owner / no disposition) is closed
- **THEN** the meeting-specific gate blocks close until that item is marked `[x]`, `[~] — tracked in #NNN`, or `[-] — <reason>` (mirroring the generic checklist markers), and the generic `authoritative_source` resolution is not consulted for the meeting issue

#### Scenario: the body is changed to meeting after a maintainer's diagnosis

- **WHEN** the latest trusted Diagnosis of an issue records `bug`, the issue author then changes the body to `## Type` / `meeting`, and `/idd-close` runs
- **THEN** the close uses the generic checklist gate, and one line says that the body says meeting while the Diagnosis records bug

##### Example: the type idd-close acts on

| trusted Diagnoses, oldest first | other Diagnoses | labels / body `## Type` | printed | exit |
| --- | --- | --- | --- | --- |
| `meeting` (MEMBER) | — | — / — | `close type #N: TYPE=meeting` | 0 |
| `bug` (OWNER) | — | — / `meeting` | `close type #N: TYPE=bug DECLARES_MEETING=yes`, then a `⚠` line that names `bug` | 0 |
| `feature` (COLLABORATOR) | — | `meeting` / — | `close type #N: TYPE=feature DECLARES_MEETING=yes`, then a `⚠` line | 0 |
| none | `meeting` (NONE) | — / `meeting` | `close type #N: TYPE=none DECLARES_MEETING=yes`, then a `⚠` line that says no trusted Diagnosis exists | 0 |
| none | — | `bug` / `bug` | `close type #N: TYPE=none DECLARES_MEETING=no` | 0 |
| `bug`, then `meeting` | — | — / — | `close type #N: TYPE=meeting` | 0 |
| `meeting`, then `bug` | — | — / — | `close type #N: TYPE=bug DECLARES_MEETING=no` | 0 |
| `bug` | a later `meeting` (CONTRIBUTOR) | — / — | `close type #N: TYPE=bug DECLARES_MEETING=no` | 0 |
| a `### Type` that begins `enhancement` | — | `enhancement` / — | `close type #N: TYPE=unknown DECLARES_MEETING=no` | 0 |
| `refactor` | — | the issue cannot be read | `close type #N: TYPE=refactor DECLARES_MEETING=unknown`, then a `⚠` line | 0 |
| the comments cannot be read | | | `Close stopped: Step 0 — …`, no `close type` line | 1 |
| issue number `7/../x` | | | `Close stopped: Step 0 — …`, no request | 1 |

- **GIVEN** an issue with the Diagnosis comments, labels and body of the row
- **WHEN** the block before Step 0 of `/idd-close` runs with only the issue number, the repository and the plugin root set
- **THEN** it prints what the row says and ends with the row's exit status, under bash and under `zsh -f`

<!-- @trace
source: idd-385-type-source
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/issue-labels.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/actionability-gate.md
tests:
  - plugins/issue-driven-dev/scripts/tests/type-source/test.sh
-->

---
### Requirement: The Action item of a meeting goes by the route of the run

The Action items of `/idd-all` SHALL say that a meeting stopped at diagnosed only when the run did not implement the issue. When `scripts/run-route.sh` answers `code` while the latest trusted Diagnosis records meeting, the item SHALL say that the run implemented code and that the type changed, and SHALL ask for a new `/idd-diagnose`.

#### Scenario: the type changed while the code was verified

- **WHEN** an unattended `--in-chain` run implemented #7 and a trusted Diagnosis with the type meeting is posted before Phase 6
- **THEN** the Action item says that #7 was implemented as code work, and not that it stopped at diagnosed

##### Example: the Action item after a change of type

| commits of the issue on the branch | latest trusted Diagnosis | the item |
| --- | --- | --- |
| one | meeting | implemented as code work; re-run `/idd-diagnose` |
| none | meeting | stopped at diagnosed; `/idd-plan` or `/idd-close` |

<!-- @trace
source: idd-384-meeting-in-a-chain
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/run-route.sh
  - plugins/issue-driven-dev/references/chain-flow.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->
