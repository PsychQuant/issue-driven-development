## MODIFIED Requirements

### Requirement: The command comes only from untracked local configuration

The gate SHALL read the command only from `ci.command` in `.claude/.idd/local.json` at one root, and SHALL NOT search parent directories or a superproject. The root is one of these three (a closed list): the repository root of an ordinary clone; the main worktree root for a linked worktree; the submodule's own work tree for a submodule checkout. A submodule checkout is recognised only when all three hold: `<root>/.git` is a regular file that is not a symbolic link, the git directory git reports is also its common directory and is the directory that file names, and `git rev-parse --show-superproject-working-tree` prints a path. Its config passes the same checks as any other. It SHALL NOT execute or infer a command from any other repository file. The gate SHALL exit 4 without running anything when that file is tracked by git under any case variant of its name, when asking git fails, when the file or a directory on its path is a symbolic link, belongs to another user, or is writable by group or others. The tracked check SHALL run from the root, not from the config's directory. The gate SHALL also exit 4 when `.claude` or `.claude/.idd` is a submodule or holds a `.git` entry, when the root is not an ordinary work tree whose `.git` is what git reports, and when the config changes during the run. A linked worktree SHALL read only the main worktree's config. The gate SHALL exit 4 when the clone's own git config defines a filter or an include. It SHALL ignore relative `PATH` entries and `BASH_ENV`. Its Python SHALL NOT import from the current directory, and it SHALL NOT prune other worktrees' records. A symlinked `.git`, `--separate-git-dir`, a linked worktree of a submodule and worktrees of a bare repository SHALL exit 4 with a message that says this kind of working copy is not supported and that a separate clone is to be used, and git older than 2.31 SHALL exit 4. Its checkout SHALL skip LFS downloads. The gate's git calls SHALL ignore repository hooks, bare-repository discovery and repository-local `GIT_*` variables.

#### Scenario: Repository ships a CI script but no config

- **WHEN** the repository contains `scripts/ci.sh` and `ci.command` is unset
- **THEN** the gate exits 3 and `scripts/ci.sh` is not executed

#### Scenario: A bare repository beside a tracked config

- **WHEN** a tracked config's directory also holds `HEAD`, `objects` and `refs`
- **THEN** the gate exits 4 and the command is not executed

#### Scenario: Submodule at .claude

- **WHEN** `.claude` is a populated submodule holding the config
- **THEN** the gate exits 4 and the command is not executed

#### Scenario: Planted git directory in a subdirectory

- **WHEN** the gate runs from a tracked subdirectory holding `HEAD`, `objects`, `refs`, `config` and a config file
- **THEN** the gate does not exit 0 and the command is not executed

#### Scenario: Config above the repository

- **WHEN** only a parent directory of the repository has the config
- **THEN** the gate exits 3 and the command is not executed

#### Scenario: Config file is tracked

- **WHEN** `.claude/.idd/local.json` is tracked by git and sets `ci.command`
- **THEN** the gate exits 4 and the command is not executed

#### Scenario: A submodule checkout uses its own config

- **WHEN** the gate runs in a repository checked out as a submodule, whose own untracked `.claude/.idd/local.json` sets `ci.command`
- **THEN** the command runs in a detached worktree of the submodule's commit, which holds the submodule's files and none of the superproject's

#### Scenario: The superproject's config is not the submodule's

- **WHEN** only the superproject has `.claude/.idd/local.json` with a command
- **THEN** the gate run in the submodule exits 3 and the command is not executed

##### Example: which root the config is read from

| Working copy | Root | Exit when that root's config sets `true` |
| ------------ | ---- | ---------------------------------------- |
| ordinary clone (`.git` is a directory) | the clone's root | 0 |
| linked worktree of an ordinary clone | the main worktree's root | 0 |
| submodule checkout (`.git` is a file, a superproject is reported) | the submodule's work tree | 0 |
| `--separate-git-dir` (no superproject) | none | 4 |
| linked worktree of a submodule | none | 4 |
