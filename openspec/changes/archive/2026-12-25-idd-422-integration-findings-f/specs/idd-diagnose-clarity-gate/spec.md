## ADDED Requirements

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
## MODIFIED Requirements

### Requirement: With a person present the gate asks before it refuses

Step 0.5 SHALL decide with `is_unattended_for` of `scripts/lib/unattended-state.sh` whether a person is present. It SHALL ask it about the folder the run works in, which the block carries as a value (the `--cwd` of the call, else the current folder): the session may be in another one, and the marker of an unattended `/idd-all` run is in the folder that run works in. The marker counts in that folder, at the top of its repository, and in the same two places of the session. When nobody is present, when that cannot be decided because the detector cannot be loaded, or when the user cannot write to the repository of the issue or that cannot be read, the step SHALL behave as before this requirement: the exit code, the output and the message are those of `scripts/clarity-gate.py`, a refusal followed by the line of requirement "A diagnosis that stops SHALL end with the line idd-all waits for", and nothing is asked.

With a person present the first block of the step SHALL hand the body to `scripts/clarity-rows.py list` (capability `idd-clarify`). It exits 0 only when the gate proceeds. When rows can be asked it prints them and exits 10, which is neither a pass nor the refusal: the skill SHALL ask them with `AskUserQuestion`, one question for each row, at most four a round, each with a choice `later`, as `references/clarity-questions.md` says. A caller that passed the `UNATTENDED MODE` directive is not asked: 10 is then a refusal.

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

#### Scenario: Nobody can answer

- **WHEN** `/idd-diagnose #42` runs unattended, or for a repository the user cannot write to
- **THEN** no row is asked, and the step ends as the gate alone does

##### Example: the same as the gate alone

| body | unattended, or no write access |
| --- | --- |
| two `surfaced` rows | exit, output and message of `clarity-gate.py`: refused, then the line `Diagnose stopped: clarity — #42 …` |
| one row deferred with the registered reason | the same: proceeds with the warning |
| all rows resolved | the same: proceeds |
| no block | the same: proceeds with the log line |
