## MODIFIED Requirements

### Requirement: Gate SHALL refuse when surfaced rows exist

The Step 0.5 gate SHALL refuse diagnosis (exit non-zero) when the target issue body contains a `### Clarity Surface` block with one or more rows whose `Status` field equals `surfaced`. The refuse message SHALL identify the surfaced row count and provide actionable next steps (resolve via `/idd-clarify --status resolved=...`, dismiss via `--status dismissed=...`, or domain-expert consultation). With a person present, and in a run of `idd-all`, the rows are asked before the gate refuses (requirement "With a person present the gate asks before it refuses"); the refusal of this requirement then follows when a row is still unanswered.

#### Scenario: Single surfaced row triggers refuse

- **WHEN** `/idd-diagnose #42` is invoked unattended and #42 body contains 1 `surfaced` row
- **THEN** the gate SHALL exit non-zero with refuse message listing 1 surfaced row + actionable next steps

#### Scenario: Mixed surfaced and resolved triggers refuse

- **WHEN** body contains 1 `surfaced` row, 1 `resolved` row, 1 `dismissed` row
- **THEN** the gate SHALL refuse (surfaced count > 0); resolved + dismissed do not cancel the surfaced row

### Requirement: With a person present the gate asks before it refuses

Step 0.5 SHALL decide with `is_unattended_for` of `scripts/lib/unattended-state.sh` whether a person is present. It SHALL ask it about the folder the run works in, which the block carries as a value (the `--cwd` of the call, else the current folder): the session may be in another one, and the marker of a `/idd-all` run is in the folder that run works in. The marker counts in that folder, at the top of its repository, and in the same two places of the session. When nobody is present, when that cannot be decided because the detector cannot be loaded, or when the user cannot write to the repository of the issue or that cannot be read, the step SHALL behave as before this requirement: the exit code, the output and the message are those of `scripts/clarity-gate.py`, a refusal followed by the line of requirement "A diagnosis that stops SHALL end with the line idd-all waits for", and nothing is asked.

With a person present the first block of the step SHALL hand the body to `scripts/clarity-rows.py list` (capability `idd-clarify`). It exits 0 only when the gate proceeds. When rows can be asked it prints them and exits 10, which is neither a pass nor the refusal: the skill SHALL ask them with `AskUserQuestion`, one question for each row, at most four a round, each with a choice `later`, as `references/clarity-questions.md` says. A caller that passed the `UNATTENDED MODE` directive is not asked: 10 is then a refusal.

When a run of `idd-all` with a question list called the skill (its arguments hold the `UNATTENDED MODE` directive and `run-questions.py active` exits 0), the rows SHALL be listed and asked whatever the marker says, as questions of the run instead of with `AskUserQuestion` (#918). A row that an earlier run deferred with the registered reason SHALL then be listed too, and `idd-all` SHALL ask about such rows also when it goes on from a finished Diagnosis without calling the skill. Without the directive and over a list that is still open the block SHALL ask nothing, end nothing and exit 3, and say how to go on (capability `run-questions`); once the list of a broken-off run was ended, the gate goes on as with a person present. A row nobody answered in time SHALL be written `deferred` with the registered reason (capability `idd-clarify`), and the verdict of the gate on the body as it was written then lets the diagnosis go on with a warning. In rest mode an issue whose clarity question has no answer is not worked on: the check before Phase 3 records it (capability `idd-all-rest`).

The second block SHALL write the answers back in one write and SHALL then give the new body to `scripts/clarity-gate.py` again. The diagnosis SHALL go on only when that block exits 0. It SHALL exit non-zero when a row is still unanswered, `later` included, and when the body cannot be read, an answer does not fit its row, the user cannot write to the repository, or the write is refused. The write SHALL attest to `scripts/gh-egress.sh` the logins the body mentioned when it was read, and no other: they were published before. A login that an answer adds is refused, the file of the answers stays, and the skill says what to change. No path of the step SHALL proceed because a question was asked: only the verdict of the gate on the body as it was written lets it proceed.

The step takes a run without either signal of `references/unattended-contract.md` for one with a person present. An agent that runs `/idd-diagnose` for somebody else and cannot show a question SHALL set the signal; when it does not, nobody answers, the rows count as `later`, and the gate refuses. The contract SHALL say so.

#### Scenario: Every row is left for later

- **GIVEN** an issue with two `surfaced` rows and a person present
- **WHEN** both are asked and the person chooses `later` for each
- **THEN** nothing is written to the issue and the gate refuses

##### Example: what the gate does with a person present

Both blocks of Step 0.5 run as written, with stand-ins for `gh` and `gh-egress.sh`; the body has two `surfaced` rows.

| answers | exit | written |
| --- | --- | --- |
| not asked yet (the first block) | 10, both rows listed, no `--status` command | no |
| `later`, `later` | 1, `SURFACED=2` | no |
| `resolved`, `later` | 1, `SURFACED=1` | the first |
| `resolved`, `dismissed` | 0, `VERDICT=proceed` | both |
| `resolved`, `dismissed`, and the write is refused | 1, no verdict | no |
| `resolved`, `dismissed`, and a question changed in between | 1 | no |

#### Scenario: The run works on another clone

- **GIVEN** an unattended run with `--cwd`, whose marker is in that clone, and a session in another folder without a marker
- **WHEN** Step 0.5 runs
- **THEN** no row is asked, and the step ends as the gate alone does

##### Example: where the marker is looked for

The first block of Step 0.5 runs as written from a folder that is not the clone; the body has two `surfaced` rows.

| marker | the run works in | exit | rows listed |
| --- | --- | --- | --- |
| none | the clone | 10 | both |
| in the clone | the clone | 1 | none |
| in the clone | a folder of the clone | 1 | none |
| in a folder of the clone | that folder | 1 | none |
| in the folder of the session | the clone | 1 | none |
| the detector cannot be loaded | the clone | 1 | none |
| none | a folder that does not exist | 1, nothing is read | none |

#### Scenario: The body already mentions somebody

- **WHEN** the body holds `@login` tokens of its own and an answer is written back
- **THEN** those logins do not stop the write, and a login that an answer adds does

##### Example: which logins are attested

The body holds `@alice`, `@bob-2` and `@code` in backticks; the write goes through the mention check of `gh-egress.sh`.

| the reason of an answer | exit | written |
| --- | --- | --- |
| no login | 0, `--mention-attested=alice,bob-2` | yes |
| `ask @carol` | 1, names `@carol` and the answers file | no |

#### Scenario: A run asks and nobody answers

- **GIVEN** a run of `/idd-all #42` with a question list, and two `surfaced` rows
- **WHEN** Step 0.5 runs and nobody answers in time
- **THEN** both rows were printed as questions, both are written `deferred` with the registered reason, the diagnosis goes on with a warning, and the run does not merge by itself

#### Scenario: Nobody can answer

- **WHEN** `/idd-diagnose #42` runs unattended without a question list, or for a repository the user cannot write to
- **THEN** no row is asked, and the step ends as the gate alone does

##### Example: the same as the gate alone

| body | unattended, or no write access |
| --- | --- |
| two `surfaced` rows | exit, output and message of `clarity-gate.py`: refused, then the line `Diagnose stopped: clarity — #42 …` |
| one row deferred with the registered reason | the same: proceeds with the warning |
| all rows resolved | the same: proceeds |
| no block | the same: proceeds with the log line |
