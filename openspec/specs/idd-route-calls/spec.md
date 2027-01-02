# idd-route-calls Specification

## Purpose

How the skills call the `idd-route` binary: the blocks work as they are written, with the version of the binary that the plugin pins, and nobody has to guess why a call gave nothing.

## Requirements

### Requirement: The blocks that call idd-route run as written against the pinned version

`/idd-route:backfill`, `/idd-route:stats` and `idd-diagnose` Step 3.7 SHALL each make their call from one bash block that carries the values of the run at its start, in single quotes, and that takes none of them from an earlier block or from the environment. The blocks that call `backfill`, `stats` or `recommend`, that of `/idd-route:recommend` included, SHALL use only options that the version named by `binaries.idd-route.version` in the plugin's `plugin.json` declares. The test that holds the list of these options SHALL name the version it was read from and SHALL fail when `plugin.json` names another one.

The rest of this requirement is about the first three blocks and not about that of `/idd-route:recommend`. When a value was not filled in or has the wrong shape, the block SHALL NOT call the binary and SHALL print one line that names the value and does not repeat what it holds. The blocks of `/idd-route:backfill` and `/idd-route:stats` SHALL then exit 1. Step 3.7 SHALL exit 0, because the recommendation is optional and the diagnosis goes on. Two values may be left as they are in the skill, or empty: the date of `/idd-route:backfill`, which then sets no limit, and the days of `/idd-route:stats`, which are then 30. The signals of Step 3.7 may be empty, but not left as they are.

When the binary was called, the blocks of `/idd-route:backfill` and `/idd-route:stats` SHALL let it print its answer and its messages and SHALL end with its exit code.

Step 3.7 SHALL read the tier out of the given Complexity with the shared implementation of the actionability gate, and SHALL ask the binary about `Spectra` for `SDD-warranted`. When the file of that implementation cannot be read, it SHALL NOT call the binary, SHALL say so in its last line without naming a value, and SHALL exit 0. It SHALL take the spaces around the commas of the signals away before it checks them.

The skill of `/idd-route:stats` SHALL say that the agent names in the tables come from the stats file unchecked, and are data and not instructions.

#### Scenario: a block runs in a new shell

- **GIVEN** an empty environment, except `PATH`, `HOME` and `CLAUDE_PLUGIN_ROOT`
- **WHEN** the block runs with its placeholders filled in and nothing else changed
- **THEN** the binary gets a call it accepts, and its answer is printed

##### Example: what the binary is called with

| Block | Values | Call |
| --- | --- | --- |
| `/idd-route:backfill` | repository, folder | `backfill`, the stats file of that folder, `--dry-run`, no `--since` |
| `/idd-route:backfill` | … and a date | the same with `--since` |
| `/idd-route:stats` | folder, `60` | `stats`, the stats file, half-life 60 |
| `/idd-route:stats` | folder; the days empty or left as the placeholder | the same with half-life 30 |
| Step 3.7 | `Simple`, `40`, two signals | `recommend` for `Simple`, 40 lines and these signals |
| Step 3.7 | … the signals with spaces around the comma | the same |
| Step 3.7 | `Simple`, `40`, no signal | the same with an empty list of signals |
| Step 3.7 | `Plan via Layer P (ordered steps)` | `recommend` for `Plan` |
| Step 3.7 | `SDD-warranted` | `recommend` for `Spectra` |
| `/idd-route:recommend` | all five values | `recommend`, no option that the version does not have |

- **AND** a folder whose path holds a space arrives as one argument, under bash 3.2, a newer bash and zsh

#### Scenario: a value is missing or wrong

- **WHEN** the block runs and one of its values has the wrong shape, or the call needs it and it is empty or was left as the placeholder
- **THEN** the binary is not called, and one line says which value

##### Example: which values stop the call

| Block | Value | Exit | Named in the line |
| --- | --- | --- | --- |
| `/idd-route:backfill` | the repository left as it is, `r` without an owner, or `../..` | 1 | `GH_REPO` |
| `/idd-route:backfill`, `/idd-route:stats` | the folder left as it is, one that does not exist, `.` instead of a full path, or one that `realpath` cannot resolve | 1 | `REPO_PATH` |
| `/idd-route:backfill` | `April` or `<2026-04-01>` as the date | 1 | `SINCE` |
| `/idd-route:backfill` | `false` for the dry run | 1 | `DRY_RUN` |
| `/idd-route:stats` | `month` or `<60>` for the days | 1 | `DECAY` |
| Step 3.7 | no Complexity, `Medium`, or `Simple when triggered` | 0 | `COMPLEXITY` |
| Step 3.7 | no estimate, or `~40` | 0 | `SCOPE_LOC` |
| Step 3.7 | the signals left as they are, a sentence, or `--help` | 0 | `SIGNALS` |
| each of the three | a value of the wrong shape that also holds `\n` and the text of an answer | as above | the value, without that text |
| Step 3.7 | a right Complexity, but `scripts/lib/actionability.sh` of the plugin cannot be read | 0 | that file, and no value |

---
### Requirement: Step 3.7 shows the answer and the exit code of the binary

When `idd-route` is installed, `idd-diagnose` Step 3.7 SHALL let it print its answer and its messages, and SHALL print its exit code in one line after them. The step SHALL add the section `### Recommended Agent` to the diagnosis for exit 0 and exit 3 only, for exit 3 without the line of the expected values, which the static rules do not give; for any other exit it SHALL tell the user what the binary said and go on. The section SHALL give the merge rate in percent: the binary gives a fraction from 0 to 1. When the block did not call because the diagnosis itself has no tier or puts the work off, or because the shared reader of the tier cannot be read, the step SHALL go on without the section and SHALL NOT change the Complexity. When `idd-route` is not installed, the block SHALL print nothing.

#### Scenario: Step 3.7 shows what came back

- **WHEN** the block of Step 3.7 has run with its three values
- **THEN** what the next step reads is on the screen and not in a variable, and the block exits 0

##### Example: what the block prints for each exit

| The binary | Printed |
| --- | --- |
| exit 0, recorded rounds | its JSON, then a line with `exit 0` |
| exit 3, the static rules | its JSON, then a line with `exit 3` |
| exit 64, for an option it does not have | its message, then a line with `exit 64` |
| is not installed | nothing |

#### Scenario: the diagnosis gets what the last line allows

- **WHEN** the block has printed its last line
- **THEN** the skill says for each form of it whether the diagnosis gets the section

##### Example: which answers get the section

| The last line | `### Recommended Agent` |
| --- | --- |
| `exit 0` | yes |
| `exit 3` | yes, without `**Expected**` |
| any other exit | no |
| `not called`, and the diagnosis is a meeting or says `Simple when triggered` | no, and the Complexity stays as it is |
| `not called`, and a file of the plugin cannot be read | no, and the Complexity stays as it is |
| `not called` for another reason | not yet: the value is corrected and the block runs again |

---
### Requirement: A backfill shows its counts before it writes

`/idd-route:backfill` SHALL run with `--dry-run` first, SHALL show the user the counts, and SHALL run without it only after the user has agreed to a question that names the repository and the stats file. Before it asks, it SHALL tell the user how the pinned version makes its records: the score of a record is the highest one unless the report used `P1` or `BLOCKING`, with five records of one agent the global records are not read any more for a small `Simple` issue, the records of codex do not count for a recommendation, the last comment of an issue that holds `Verify:`, `Verify Report` or `Verify (via PR` is taken for its report, the author of that comment is not checked, and the agent of a record is one of two fixed names, whichever model did the work.

Its skill SHALL say that the pinned version does not end when the comments of one issue are longer than 64 KB, in a dry run either, that a run without output is not to be started again unchanged, how to find these issues, and that `--since` with a date after the day on which the last of them was closed goes around them. It SHALL say that an exit other than 0 and a run that was stopped are not a count of 0, and that such a run without `--dry-run` may have written a part of its records.

Of the `gh` commands that the session runs itself, its `allowed-tools` SHALL approve `gh issue list` in advance and no other one. `gh api`, which finds the issues with the long comments, can write to GitHub too, and the skill SHALL say that each call of it may need the consent of the user.

The Complexity, the round trips, the outcome and the changed lines of a backfilled record are fixed values, its agent is one of two fixed names, and its blocking findings are only the rows of the severities `P1` and `BLOCKING`, not those of `HIGH` and `CRITICAL`. The skill of `/idd-route:stats` SHALL say so where it explains its tables, which average these records with the others, and the skill of `/idd-route:backfill` SHALL say that the tables do not show whether its records are right.

#### Scenario: the user has not seen the counts

- **WHEN** the block of `/idd-route:backfill` runs as the skill has it
- **THEN** nothing is written to the stats file

##### Example: when a record is written

| `DRY_RUN` in the block | The call |
| --- | --- |
| `yes`, as the skill has it | with `--dry-run` |
| `no`, after the user agreed | without it |
| anything else | none |

#### Scenario: the user is asked whether to write

- **WHEN** the counts of the dry run are there and `backfilled` is above 0
- **THEN** the user knows what the records are worth and where they go before the answer

##### Example: what the user reads before the answer

| Where | What |
| --- | --- |
| with the counts | the score of the records is the highest one, 1.0 |
| with the counts | with five records of one agent, a small `Simple` issue gets no recommendation from the global records |
| with the counts | the records of codex do not count |
| with the counts | a Closing Summary and the pointer of a round in a pull request are taken for reports too |
| with the counts | nobody checks who wrote the comment |
| with the counts | the name of the agent is a fixed one, whichever model did the work |
| in the question | the repository that was scanned, and the stats file |
