## ADDED Requirements

### Requirement: The close stage works on the clone it is given

No process that `close-stage.py` starts SHALL get a variable of the caller that makes git use another repository than the directory it is given. The list is closed: `GIT_DIR`, `GIT_WORK_TREE`, `GIT_COMMON_DIR`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`, `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_NAMESPACE`, `GIT_PREFIX`. The stage SHALL read, merge for and clean up the repository of `--cwd`, and SHALL leave the one those variables name as it was.

#### Scenario: A named run started where GIT_DIR is set

- **GIVEN** a shell whose `GIT_DIR` names another repository
- **WHEN** the close stage merges the run's pull request and deletes its branch
- **THEN** every read and write is made in the repository of `--cwd`

##### Example: the caller's git location variables

| Variables set to another repository | Repository the stage works on | The other repository |
| --- | --- | --- |
| `GIT_DIR`, `GIT_WORK_TREE`, `GIT_COMMON_DIR`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY` | `--cwd` | unchanged |
