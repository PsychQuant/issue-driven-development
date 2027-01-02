# idd-diagnose-clarity-gate Specification

## Purpose

Define the `/idd-diagnose` Step 0.5 Clarity Surface PR Gate — the hard-refuse gate that enforces the third IDD quality axis (terminology / semantic accuracy) before diagnosis proceeds to Layer V vagueness scoring + complexity routing. The gate scans the target issue body for a `### Clarity Surface` annotation block (per `/idd-clarify` skill output schema) and REFUSES diagnosis when unresolved rows exist, mirroring the PR Gate Check precedent in `/idd-close` Step 1.5 and fail-fast discipline in `/idd-all-chain` #119.

v2.74.0+ #137 extends the gate with **reason-pattern accept**: `deferred` rows whose `reason` field matches the registry-cited literal `unattended-auto-Step-4.6-deferred` (from `plugins/issue-driven-dev/rules/append-vs-modify.md` § Reason pattern registry) are treated as PROCEED-with-warn instead of REFUSE, enabling unattended chains (`/loop`, `/idd-all` PR mode, `/idd-all-chain`) to continue without silent break. Non-matched `deferred` rows (legacy clarify-failed cases, manual defer with no reason or different reason) preserve the original REFUSE behavior for backward compatibility.

Sourced from #135 (initial hard-refuse baseline) + #137 (reason-pattern accept + legacy backward-compat preservation).

## Requirements

### Requirement: Gate SHALL refuse when surfaced rows exist

The Step 0.5 gate SHALL refuse diagnosis (exit non-zero) when the target issue body contains a `### Clarity Surface` block with one or more rows whose `Status` field equals `surfaced`. The refuse message SHALL identify the surfaced row count and provide actionable next steps (resolve via `/idd-clarify --status resolved=...`, dismiss via `--status dismissed=...`, or domain-expert consultation). With a person present, and in a run of `idd-all`, the rows are asked before the gate refuses (requirement "With a person present the gate asks before it refuses"); the refusal of this requirement then follows when a row is still unanswered.

#### Scenario: Single surfaced row triggers refuse

- **WHEN** `/idd-diagnose #42` is invoked unattended and #42 body contains 1 `surfaced` row
- **THEN** the gate SHALL exit non-zero with refuse message listing 1 surfaced row + actionable next steps

#### Scenario: Mixed surfaced and resolved triggers refuse

- **WHEN** body contains 1 `surfaced` row, 1 `resolved` row, 1 `dismissed` row
- **THEN** the gate SHALL refuse (surfaced count > 0); resolved + dismissed do not cancel the surfaced row

---
### Requirement: Gate SHALL refuse legacy deferred rows (no registry-cited reason)

The Step 0.5 gate SHALL refuse diagnosis when the target issue body contains a `### Clarity Surface` block with one or more `deferred` rows whose `Reason` field is absent, empty, or set to a literal NOT registered in `plugins/issue-driven-dev/rules/append-vs-modify.md` § Reason pattern registry. These represent legacy clarify-failed deferrals or manual defer actions that require human resolution before diagnosis proceeds. With a person present they are asked first, like `surfaced` rows.

#### Scenario: Deferred row with no Reason field (legacy schema)

- **WHEN** body contains 1 `deferred` row using the legacy 4-column schema (no Reason column)
- **THEN** the gate SHALL refuse with retry hint message

#### Scenario: Deferred row with non-registry reason

- **WHEN** body contains 1 `deferred` row with `Reason=clarify-failed-network` (not registered in the canonical registry)
- **THEN** the gate SHALL refuse, treating the row as legacy / manual defer

---
### Requirement: Gate SHALL proceed-with-warn for registry-cited unattended-auto deferred rows

The Step 0.5 gate SHALL accept (proceed with warn audit line) when the target issue body's `### Clarity Surface` block contains `deferred` rows whose `Reason` field matches the registry-cited literal `unattended-auto-Step-4.6-deferred` (per `plugins/issue-driven-dev/rules/append-vs-modify.md` § Reason pattern registry). The gate SHALL emit a warn audit line to stderr identifying the count of auto-deferred rows and noting that `/idd-all` Phase 6 final report Action items section will surface them for human review. The gate SHALL NOT refuse on these rows alone.

#### Scenario: Single auto-deferred row proceeds

- **WHEN** body contains 1 `deferred` row with `Reason=unattended-auto-Step-4.6-deferred` and no other unresolved rows
- **THEN** the gate SHALL proceed to Step 1 and SHALL emit a warn audit line such as `[Step 0.5] 1 row(s) auto-deferred under unattended mode (reason: unattended-auto-Step-4.6-deferred) — proceeding with warn`

#### Scenario: Mixed auto-deferred and surfaced refuses

- **WHEN** body contains 1 `deferred` row with `Reason=unattended-auto-Step-4.6-deferred` AND 1 `surfaced` row
- **THEN** the gate SHALL refuse (surfaced row blocks regardless of auto-deferred status); the refuse message SHALL distinguish surfaced vs auto-deferred vs legacy-deferred counts

#### Scenario: Mixed auto-deferred and legacy-deferred refuses

- **WHEN** body contains 1 `deferred` row with `Reason=unattended-auto-Step-4.6-deferred` AND 1 `deferred` row with no Reason field
- **THEN** the gate SHALL refuse (legacy-deferred row blocks); the refuse message SHALL distinguish auto-deferred count (proceed-eligible) from legacy-deferred count (blocking)

---
### Requirement: Reason regex SHALL be dot-escaped and anchored

The Step 0.5 gate SHALL match the registry-cited reason literal using a strict regex anchored at both ends with dot characters escaped: `^unattended-auto-Step-4\.6-deferred$`. Case-sensitive match. Sub-string matches or unanchored regex SHALL NOT trigger the proceed-with-warn behavior.

#### Scenario: Anchored regex rejects suffix variant

- **WHEN** body contains 1 `deferred` row with `Reason=unattended-auto-Step-4.6-deferred-extra` (extra suffix)
- **THEN** the gate SHALL NOT accept this as registry-cited (regex is anchored), and the row SHALL be classified as legacy-deferred → REFUSE

#### Scenario: Case-sensitive match

- **WHEN** body contains 1 `deferred` row with `Reason=Unattended-Auto-Step-4.6-Deferred` (capitalized variant)
- **THEN** the gate SHALL NOT accept (case-sensitive regex), and the row SHALL be classified as legacy-deferred → REFUSE

---
### Requirement: Gate SHALL proceed silently when block is absent (legacy backward-compat)

The Step 0.5 gate SHALL proceed to Step 1 when the target issue body contains no `### Clarity Surface` block (legacy issues filed before v2.71.0). The gate SHALL emit a single log line acknowledging the legacy pattern. The gate SHALL NOT refuse on missing block.

#### Scenario: Legacy issue with no block

- **WHEN** `/idd-diagnose #42` is invoked and #42 body has no `### Clarity Surface` block (filed before v2.71.0)
- **THEN** the gate SHALL log `[Step 0.5] no Clarity Surface block found (legacy issue — pre-v2.71.0). Proceeding to Step 1.` and proceed

---
### Requirement: Gate SHALL proceed when all rows are resolved / dismissed / passed

The Step 0.5 gate SHALL proceed to Step 1 when the target issue body contains a `### Clarity Surface` block whose rows are all in the `resolved`, `dismissed`, or `passed` status (no `surfaced` and no `deferred` rows of any kind). The gate SHALL proceed silently in this case (no warn line).

#### Scenario: All rows resolved

- **WHEN** body contains 3 rows all with `Status=resolved`
- **THEN** the gate SHALL proceed to Step 1 silently

#### Scenario: All rows passed (empty surface marker)

- **WHEN** body contains 1 row `(none) | — | no issues detected | passed`
- **THEN** the gate SHALL proceed to Step 1 silently (passed marker is explicit "scan ran, no issues found")

---
### Requirement: Unattended-auto contract SHALL align with /idd-clarify and /idd-all

The reason literal recognized by this gate SHALL match exactly the literal written by `/idd-clarify` Step 4.8.A (unattended-mode auto-defer) and the literal scanned by `/idd-all` Phase 6 final report's Action items surface. The literal SHALL be defined in `plugins/issue-driven-dev/rules/append-vs-modify.md` § Reason pattern registry as the single source of truth. Drift between the three citing sites (gate / writer / surface) constitutes a contract violation detectable by grep audit.

#### Scenario: Cross-site literal alignment grep check

- **WHEN** `grep -rc "unattended-auto-Step-4.6-deferred" plugins/issue-driven-dev/skills/` is executed and the registry contains the literal
- **THEN** at least three SKILL.md files (`idd-clarify`, `idd-diagnose`, `idd-all`) SHALL each contain at least one occurrence of the literal (citing the registry), and `plugins/issue-driven-dev/rules/append-vs-modify.md` SHALL contain exactly one occurrence (the registry source)

---
### Requirement: A Status outside the five values SHALL count as unresolved

The Step 0.5 gate SHALL find the Status column of a `### Clarity Surface` table from the table's header (the header cell that reads `Status`) and SHALL judge every row of that table by its Status cell. The values are a closed list of five, and no other spelling SHALL be read as one of them: `surfaced`, `deferred`, `resolved`, `dismissed`, `passed`, each exactly as spelled, alone or followed by a space and further text (as in `resolved @ <time> (reason: …)`). A row whose Status cell holds anything else, is empty, or is missing because the row is too short SHALL count as unresolved, and the gate SHALL refuse. The refusal SHALL list the five values and SHALL say, for each such row, its number and what its Status cell holds. The number SHALL be the one `/idd-clarify --status` takes: rows are counted over the whole body, as `scripts/clarity-rows.py` counts them (capability `idd-clarify`). A row that `--status` cannot reach (a first table without a Status column in a second or later block) SHALL be named without a number. When the first table of a block has a header without a Status column, every row of that table SHALL count as unresolved.

The reading SHALL be done by `scripts/clarity-gate.py`; the skill SHALL NOT count rows with a pattern of its own. The helper SHALL print one line, `clarity #N: VERDICT=proceed|refuse BLOCK=yes|no SURFACED=a DEFERRED_LEGACY=b DEFERRED_AUTO=c UNRECOGNISED=d`, and SHALL exit 0 on proceed and 1 on refuse.

A table SHALL be read whether or not its rows begin with `|`, which Markdown does not require: a run of consecutive lines that each hold a `|`, whose header is the line directly above the first separator line of the run.

A fenced code block SHALL be read as CommonMark defines it: opened by at most three leading blanks and at least three backticks (with no further backtick on the line) or at least three tildes, and closed only by a line that holds nothing but the same character, at least as many of them. When a fence is still open at the end of the body and holds a `### Clarity Surface` heading, or rows of a block that began before it, the gate SHALL refuse, counting one unrecognised row, and SHALL name the line the fence was opened on; it SHALL NOT report that the body has no block.

The following SHALL stay as they were: a block that appears only inside a closed fenced code block is not a block; the block ends before the next heading of level 1, 2 or 3; a row that has no header above it, or that sits in a later table without a Status column, counts only when one of its cells is exactly `surfaced` or `deferred`.

#### Scenario: A row with Status open

- **WHEN** the block's table has one row whose Status cell is `open`
- **THEN** the gate SHALL refuse, and the message SHALL list the five values and say that row 1 has Status `open`

#### Scenario: Resolved with a suffix

- **WHEN** every row's Status cell begins with `resolved` or `dismissed` followed by a space and further text
- **THEN** the gate SHALL proceed

#### Scenario: A table of another section

- **WHEN** the block's rows are all resolved and a table under the following `## Current Status` has a cell `open`
- **THEN** the gate SHALL proceed

##### Example: a Status outside the five is an unresolved row

The table has the header `Type | Source | Question for you | Status` unless the row says otherwise.

| Status cells of the block's rows | verdict | counted as |
| --- | --- | --- |
| `open` | refuse | 1 unrecognised |
| `open` four times | refuse | 4 unrecognised |
| `Surfaced` | refuse | 1 unrecognised |
| an empty cell | refuse | 1 unrecognised |
| `resolvedish` | refuse | 1 unrecognised |
| `resolved`, `open` | refuse | 1 unrecognised |
| `resolved @ 2026-11-11T13:57:58Z (reason: …)`, `resolved (was: dismissed @ …)`, `dismissed` | proceed | nothing |
| `passed` | proceed | nothing |
| `surfaced` | refuse | 1 surfaced |
| header `Type \| Source \| Question for you \| State`, two rows | refuse | 2 unrecognised |

##### Example: a table without leading pipes, and code fences

| the issue body | verdict | counted as |
| --- | --- | --- |
| a block whose table has no leading pipes, with rows `surfaced`, `open` and `resolved` | refuse | 1 surfaced, 1 unrecognised |
| a line `One of a \| b applies:` directly above a table with a row `open` | refuse | 1 unrecognised |
| a block with a surfaced row between two `~~~` lines, or between two lines of four backticks | proceed | no block |
| `~~~`, three backticks, `~~~`, then a block with a surfaced row | refuse | 1 surfaced |
| four blanks and three backticks, then a block with a surfaced row | refuse | 1 surfaced |
| a fence that is never closed, then a block with a surfaced row | refuse | 1 unrecognised |
| a block heading, then a fence that is never closed, then a surfaced row | refuse | 1 unrecognised |

#### Scenario: A row of a second block with Status open

- **WHEN** a table before that row, in the same block or in an earlier one, has rows of its own
- **THEN** the message SHALL count those rows too, so that `/idd-clarify --status` with the number it gives reaches that row

##### Example: the number the message gives

One body: a first block with a table (`resolved`, `done`), a table without a Status column (one row `open`) and a table (`todo`), then a second block (`pending`).

| row | the message says |
| --- | --- |
| `done` | row 2 |
| `todo` | row 3 |
| `pending` | row 4 |
| `open`, in a table without a Status column that is not the first of the body | not named |


<!-- @trace
source: idd-322-fix1
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/scripts/project-test.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/scripts/clarity-gate.py
  - plugins/issue-driven-dev/scripts/lib/diagnosis.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/references/project-tests.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/scripts/check-diagnosis-readiness.sh
  - plugins/issue-driven-dev/scripts/lib/ghread.py
tests:
  - plugins/issue-driven-dev/scripts/tests/project-test/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh
  - plugins/issue-driven-dev/scripts/tests/check-diagnosis-readiness/test.sh
  - plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh
  - plugins/issue-driven-dev/scripts/tests/clarity-gate/test.sh
-->

---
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

<!-- @trace
source: idd-322-clarity-gate-status-values
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/scripts/clarity-gate.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/clarity-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/clarity-block-and-row/test.sh
-->

---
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

---
### Requirement: A diagnosis that stops SHALL end with the line idd-all waits for

When `/idd-diagnose` stops and has written no Diagnosis, the last line of its report SHALL begin with `Diagnose stopped:` and SHALL name the reason and the issue. `/idd-all` ends its run of that issue on this line (capability `meeting-issue-type`); without it the run would go on from a Diagnosis that was already on the issue.

The blocks that stop SHALL print the line as the last line of their standard output: Step 0.4 when `scripts/tracker-check.py` does not exit 0; both blocks of Step 0.5 when the gate refuses, the issue body cannot be read, the rows cannot be listed or the answers are not written; and the pre-flight of the root cause analysis when the plugin or the skill it delegates to is not there. The line of a missing author lookup (capability `meeting-issue-type`) stays as it is. Where no block prints the line, the skill SHALL write it itself: when an exit 10 of Step 0.5 counts as a refusal, and at any other stop without a Diagnosis.

A block SHALL NOT print the line when it goes on, when it exits 10 to have rows asked, or when a value was not filled in: such a block is filled in and run again.

#### Scenario: Step 0.5 refuses inside a run of idd-all

- **GIVEN** an issue with an older Diagnosis and an unanswered Clarity row
- **WHEN** `/idd-all` has it diagnosed again and Step 0.5 refuses
- **THEN** the last line is `Diagnose stopped: clarity — #N …`, and the run ends there and does not go on from the older Diagnosis

##### Example: the last line of a block that refuses

Both blocks of Step 0.5 run as written for issue 42, with stand-ins for `gh` and `gh-egress.sh`; the body has two `surfaced` rows.

| block | what happens | `Diagnose stopped: clarity — #42 …` |
| --- | --- | --- |
| first, nobody to ask | the gate refuses | the last line |
| first | the body cannot be read | the last line |
| first, a person present | exit 10, the rows are listed | not printed |
| first | the folder does not exist | not printed |
| second | every row left for later | the last line |
| second | the write is refused | the last line |
| second | both rows answered | not printed |

#### Scenario: Another step stops the diagnosis

- **WHEN** Step 0.4 finds a tracker, or superpowers is not installed when the root cause analysis starts
- **THEN** the last line begins with `Diagnose stopped:` and names the issue

##### Example: the last line of the other stops

| step | the last line begins with |
| --- | --- |
| Step 0.4, issue 2 is a tracker | `Diagnose stopped: tracker — #2` |
| the pre-flight for issue 7, superpowers is missing | `Diagnose stopped: superpowers — #7` |
| the same, superpowers is there | nothing is printed |

---
