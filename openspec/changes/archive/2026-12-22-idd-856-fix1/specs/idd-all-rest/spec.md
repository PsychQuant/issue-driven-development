## MODIFIED Requirements

### Requirement: The directory of an issue has the configuration of the run

`rest-queue.py start` SHALL ask `idd-ci-gate.sh status` about the repository at `--cwd` before it prints the list and before it writes the run state. When the answer is not that a command is configured (exit 0) or that remote CI decides (exit 10), it SHALL begin no run and resume none: it SHALL exit with code 3, and its reason line SHALL hold what the gate says, which names how to set it. The gate's command SHALL NOT be run. `next` SHALL ask the same before it hands out an issue it has not handed out yet, and SHALL exit with code 3 and hand out nothing when the answer is no longer one of those two; a change from one of the two to the other is no reason to stop. It SHALL ask once more in the clone, about the file that was copied into it, before the clone is moved to its place, with the same consequence: the file it was copied from can have changed in between.

Into the clone of every issue `next` SHALL write the main folder's `.claude/.idd/local.json`, the whole file byte for byte. The main folder is the main working tree of the repository at `--cwd`, the one whose file the gate reads. The conditions are those of the clone of a second session (capability `concurrent-session-tree-lock`, requirement "The standalone clone of an escalating session", conditions 1 to 5), decided by the same module `scripts/lib/configcopy.py`: a file git tracks, a symbolic link, a file of another user or one that others can write is never taken along. When the file cannot be taken along, `next` SHALL exit with code 3 and SHALL NOT hand the issue out. The clone's own exclude file SHALL hold the path before the file is written, so that `git status` in the clone does not list it. When git would list it all the same (a `.gitignore` of the repository un-ignores it), no copy SHALL be left in the clone.

#### Scenario: a run in a repository with a local CI command

- **GIVEN** a repository whose untracked `.claude/.idd/local.json` sets `ci.command`
- **WHEN** `start` and `next` run
- **THEN** the directory of the issue holds the same file, its `git status` is empty, and `idd-ci-gate.sh status` asked there exits 0

##### Example: a run without a configured CI gate does not begin

| `.claude/.idd/local.json` at the main folder | `start` |
| --- | --- |
| absent | exits 3, says the CI gate is not configured; no list, no run state |
| sets `github_repo` only | exits 3, the same |
| tracked by git | exits 3, says it is tracked by git |
| writable by the group | exits 3, says so |
| `ci.mode` is `remote` | exits 0 |
| `ci.command` is set | exits 0, and the command was not run |

##### Example: the directory of an issue has the configuration of the run

- **GIVEN** a file that sets `ci.command` and `pr_policy`
- **WHEN** `start` and `next` run
- **THEN** the file in the directory of the issue has the same bytes, `git status --untracked-files=all` there is empty, and the gate asked there is configured
- **AND** started in a linked worktree, the directory holds the file of the main working tree
- **AND** when the file was removed after `start`, `next` exits 3, prints no issue and makes no directory; once it is back, `next` hands the issue out

##### Example: a configuration that could be committed is not taken along

- **GIVEN** a repository whose tracked `.gitignore` un-ignores `.claude/.idd/local.json`, and a file there that sets `ci`
- **WHEN** `start` and `next` run
- **THEN** `next` exits 3, says that git would not ignore the file, hands out nothing, and no copy of the file is in the clone it made

##### Example: the gate is asked in the clone about the file that was copied

- **GIVEN** a `next` that has asked the gate and is about to make the clone
- **WHEN** `ci` is taken out of the main folder's file before the copy is made
- **THEN** that `next` exits 3, says that the CI gate is not configured, and hands out nothing
- **AND** after `ci.mode` was set to `remote`, the next call hands the issue out
