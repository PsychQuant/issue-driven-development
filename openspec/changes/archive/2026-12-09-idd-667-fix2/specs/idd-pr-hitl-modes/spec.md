## MODIFIED Requirements

### Requirement: The close stage gives no process GIT_CONFIG

No process that `close-stage.py` starts SHALL get `GIT_CONFIG` from the environment of its caller (#667), in a run that names its issue as in a rest run: `git config` takes it for the file it reads and writes, so the clean-up of `delete-branch`, which removes the section of the run's branch from the git config of the clone, would remove it from that file instead and leave the clone's section in place. Every process `close-stage.py` starts goes through one of two functions, each of which gives it the caller's environment without `GIT_CONFIG`: `run_cmd` of `lib/ghread.py`, and, for the reads of `lib/reststate.py` in a directory a rest run made, `_out` of that module. Other variables of git's environment that move a write (`GIT_DIR`, `GIT_COMMON_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`) are not part of this requirement: `run_cmd` passes them on in the close stage of a run that names its issue (#675); `_out` gives none of them to the process it starts.

#### Scenario: delete-branch with GIT_CONFIG set

- **WHEN** `close-stage.py delete-branch` runs after the close stage merged the pull request, with `GIT_CONFIG` naming a file outside any repository
- **THEN** the branches are handled as without it, the section of the run's branch is removed from the clone's git config, and the file `GIT_CONFIG` names is as it was

##### Example: delete-branch under GIT_CONFIG

| with `GIT_CONFIG` naming | the command | afterwards |
| --- | --- | --- |
| a config file outside any repository that has a section for the run's branch | `delete-branch` after the close stage merged pull request 9, both branches at its head | both branches are deleted and the clone is on the default branch; that file is as it was; the config of the clone can be read and has no key of the branch and no header of its section |

- **GIVEN** a run whose close stage merged pull request 9, and `GIT_CONFIG` naming the file of the first column
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** it is as the last column says
