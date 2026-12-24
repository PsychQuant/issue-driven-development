## MODIFIED Requirements

### Requirement: Gate SHALL refuse when surfaced rows exist

The Step 0.5 gate SHALL refuse diagnosis (exit non-zero) when the target issue body contains a `### Clarity Surface` block with one or more rows whose `Status` field equals `surfaced`. The refuse message SHALL identify the surfaced row count and provide actionable next steps (resolve via `/idd-clarify --status resolved=...`, dismiss via `--status dismissed=...`, or domain-expert consultation). With a person present the rows are asked before the gate refuses (requirement "With a person present the gate asks before it refuses"); the refusal of this requirement then follows when a row is still unanswered.

#### Scenario: Single surfaced row triggers refuse

- **WHEN** `/idd-diagnose #42` is invoked unattended and #42 body contains 1 `surfaced` row
- **THEN** the gate SHALL exit non-zero with refuse message listing 1 surfaced row + actionable next steps

#### Scenario: Mixed surfaced and resolved triggers refuse

- **WHEN** body contains 1 `surfaced` row, 1 `resolved` row, 1 `dismissed` row
- **THEN** the gate SHALL refuse (surfaced count > 0); resolved + dismissed do not cancel the surfaced row

### Requirement: Gate SHALL refuse legacy deferred rows (no registry-cited reason)

The Step 0.5 gate SHALL refuse diagnosis when the target issue body contains a `### Clarity Surface` block with one or more `deferred` rows whose `Reason` field is absent, empty, or set to a literal NOT registered in `plugins/issue-driven-dev/rules/append-vs-modify.md` § Reason pattern registry. These represent legacy clarify-failed deferrals or manual defer actions that require human resolution before diagnosis proceeds. With a person present they are asked first, like `surfaced` rows.

#### Scenario: Deferred row with no Reason field (legacy schema)

- **WHEN** body contains 1 `deferred` row using the legacy 4-column schema (no Reason column)
- **THEN** the gate SHALL refuse with retry hint message

#### Scenario: Deferred row with non-registry reason

- **WHEN** body contains 1 `deferred` row with `Reason=clarify-failed-network` (not registered in the canonical registry)
- **THEN** the gate SHALL refuse, treating the row as legacy / manual defer

### Requirement: The gate SHALL stop when the issue body cannot be read

When the read of the issue body fails, Step 0.5 SHALL stop with a message that says the gate was not evaluated, and SHALL ask nothing. A failed read SHALL NOT be treated as a body without a `### Clarity Surface` block.

#### Scenario: The read fails

- **WHEN** the command that reads the issue body exits non-zero
- **THEN** the step SHALL exit non-zero and SHALL NOT print the line about a legacy issue without a block

##### Example: a failed read is not a body without a block

The first Step 0.5 block is run as written, unattended, with a stand-in for `gh`.

| the read of the issue body | exit | output |
| --- | --- | --- |
| fails | 1 | says the Clarity Surface gate was not evaluated; no line about a body without a block |
| returns a block with one row whose Status is `open` | 1 | `clarity #42: VERDICT=refuse …` |
| returns a block whose rows are all resolved | 0 | `clarity #42: VERDICT=proceed …` |

## ADDED Requirements

### Requirement: With a person present the gate asks before it refuses

Step 0.5 SHALL decide with `is_unattended` of `scripts/lib/unattended-state.sh` whether a person is present. When nobody is, or when the user cannot write to the repository of the issue or that cannot be read, the step SHALL behave as before this requirement: the exit code, the output and the message are those of `scripts/clarity-gate.py`, and nothing is asked.

With a person present the first block of the step SHALL hand the body to `scripts/clarity-rows.py list` (capability `idd-clarify`). It exits 0 only when the gate proceeds. When rows can be asked it prints them and exits 10, which is neither a pass nor the refusal: the skill SHALL ask them with `AskUserQuestion`, one question for each row, at most four a round, each with a choice `later`, as `references/clarity-questions.md` says. A caller that passed the `UNATTENDED MODE` directive is not asked: 10 is then a refusal.

The second block SHALL write the answers back in one write and SHALL then give the new body to `scripts/clarity-gate.py` again. The diagnosis SHALL go on only when that block exits 0. It SHALL exit non-zero when a row is still unanswered, `later` included, and when the body cannot be read, an answer does not fit its row, the user cannot write to the repository, or the write is refused. No path of the step SHALL proceed because a question was asked: only the verdict of the gate on the body as it was written lets it proceed.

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

#### Scenario: Nobody can answer

- **WHEN** `/idd-diagnose #42` runs unattended, or for a repository the user cannot write to
- **THEN** no row is asked, and the step ends as the gate alone does

##### Example: the same as the gate alone

| body | unattended, or no write access |
| --- | --- |
| two `surfaced` rows | exit, output and message of `clarity-gate.py`: refused |
| one row deferred with the registered reason | the same: proceeds with the warning |
| all rows resolved | the same: proceeds |
| no block | the same: proceeds with the log line |
