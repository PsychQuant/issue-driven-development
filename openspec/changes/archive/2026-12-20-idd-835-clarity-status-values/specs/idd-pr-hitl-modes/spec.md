## MODIFIED Requirements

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
