## ADDED Requirements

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
