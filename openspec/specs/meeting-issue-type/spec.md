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