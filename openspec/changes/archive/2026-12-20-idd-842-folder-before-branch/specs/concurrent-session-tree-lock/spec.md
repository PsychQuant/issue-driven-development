## ADDED Requirements

### Requirement: A pull-request run settles its folder before it makes a branch

In PR mode `idd-all` SHALL ask for the tree lock through `scripts/claim-tree.sh` before it writes the unattended marker, resets or records a run state, or makes or checks out a branch, and SHALL use the folder the helper prints for every later step. It SHALL print that folder on a line that begins `→ Working in:`. A `--in-chain` run, a direct-commit run and the issues of a rest run SHALL NOT ask. A run from scratch SHALL ask again in the branch setup, when the issue has its number; until that answer it SHALL neither write nor clear the unattended marker, nor anything else, in a folder another session holds; the marker of an unattended run is then written in the folder the second answer names, and the state of the other session stays as it is.

When another live session holds the lock, the helper SHALL make the standalone clone of the issue with `idd-clone.py create` and take the lock of that clone. It SHALL exit with one of these codes (closed list): `0` with the folder on stdout; `2` usage; `3` another live session works on the issue in its clone, or the given folder is such a clone and is held; `4` the lock is held and the clone could not be made; `5` the lock is held and the issue has no number yet, with the held folder on stdout. On `3` and `4` stdout SHALL be empty and `idd-all` SHALL stop before it writes anything. A lock that cannot be written SHALL NOT stop the run.

#### Scenario: another session holds the tree

- **WHEN** `/idd-all #31` starts in PR mode while another live session holds the tree lock
- **THEN** every phase runs in `.claude/worktrees/clone-31`, and the branch of the shared folder does not change
- **AND** no unattended marker is written in the shared folder

##### Example: the folder of a pull-request run

| tree lock of the folder | issue | the clone of the issue | exit | folder |
| --- | --- | --- | --- | --- |
| free | 31 | absent | 0 | the folder itself |
| held by this session | 31 | absent | 0 | the folder itself |
| held by another live session | 31 | absent | 0 | the new clone |
| held by another live session | 31 | there, free | 0 | that clone |
| held by another live session | 31 | there, held by another live session | 3 | none |
| held, and the folder is a clone of this kind | 31 | not asked | 3 | none |
| held by another live session | no number yet | not asked | 5 | the folder itself, nothing written there |
| held by another live session, no origin | 31 | cannot be made | 4 | none |
| cannot be written | 31 | not asked | 0 | the folder itself |

### Requirement: The standalone clone holds its submodules

`idd-clone.py create` SHALL check out the submodules of the clone that have no content, at any depth, without a password prompt and without running a hook, before it prints the folder. It SHALL leave a submodule of a reused clone that has content as it is. When git cannot do it, the helper SHALL exit `3` with git's reason and print no folder; a clone that this call made SHALL be removed.

#### Scenario: a repository with a submodule

- **WHEN** `idd-clone.py create 31` runs for a repository whose default branch has a submodule that holds a submodule
- **THEN** both have their content in the clone

##### Example: the submodules of the clone

| submodule | exit | in the clone |
| --- | --- | --- |
| can be fetched, and holds another one | 0 | both have their content |
| the clone is used again, with a changed file in the submodule | 0 | the change is there |
| the clone is used again, and the submodule, or one nested in it, has no content | 0 | it has its content |
| cannot be fetched | 3 | no clone is left |
