## MODIFIED Requirements

### Requirement: A run that stops removes only its own record

`close-stage.py reset` with `--run-id` SHALL remove the run state of the issue only when the record carries that run id, looked at again under the lock that the removal holds; another run's record SHALL stay, with exit 4 and a message that says whose it is. Without a record there is nothing to remove, and it exits 0. The clean-up of a run that `idd-verify` ended at the probe SHALL pass its own run id with `--finish yes`, so that the record and the unattended marker go in one command under that lock, and on exit 4 neither is removed.

The clean-up of Phase 6 of a run that names its issue SHALL be one command as well (#620): `reset` with the run id that Step 0.7 printed, `--finish yes` and `--keep-stopped yes`, after the report and the Action items. The two options SHALL be allowed together: the gate's answer and the unattended marker go, and the run state and the result of a run that stopped without a merge or a push stay. A run that another one replaced therefore removes nothing of that other run, the marker included; when the record is gone (a person ran `reset`), the marker goes. Where the state folder does not exist, `reset --finish yes` SHALL still clear a marker that is in the git directory, and SHALL make no state folder.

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

- **GIVEN** a clone in the state of the row, with a marker and, where there is a state folder, a gate's answer
- **WHEN** the clean-up runs with the run id that Step 0.7 printed (in the last row no run id was printed, and none is given)
- **THEN** the outcome is that of the row

## ADDED Requirements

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
