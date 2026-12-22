## MODIFIED Requirements

### Requirement: The standalone clone of an escalating session

`scripts/idd-clone.py create <N> --repo-root <dir>` SHALL make the directory `.claude/worktrees/clone-<N>` below the main working tree of the repository that holds `<dir>` (for a linked worktree, its main working tree), as a clone with a git directory of its own, made the way rest mode makes the directory of an issue: `git clone --reference-if-able <main folder> --dissociate` of the URL of the main folder's `origin`. The clone SHALL be on origin's default branch at the commit origin has; a commit that exists only in the main folder is not in it. The helper SHALL print the directory as the last line of stdout and everything else on stderr.

In the clone the helper SHALL set `user.name` and `user.email` to the main folder's values when it has them, SHALL add `.claude/.idd/state/`, `.claude/worktrees/`, `.claude/.idd/tree-lock*` and `.claude/.idd/local.json` to the clone's own exclude file, and SHALL write a mark in the clone's git directory that holds the issue number and the main folder. It SHALL make sure the main folder ignores `.claude/worktrees/` through the shared exclude writer, never through a tracked `.gitignore`.

A second call for the same issue SHALL reuse the directory when it carries the mark of that issue and its origin is the main folder's origin, and SHALL change nothing in it other than checking out a submodule that has no content (requirement "The standalone clone holds its submodules") and adding the configuration below when the clone has none. A configuration file the clone already has is kept as it is, also one that an earlier version of the helper wrote with the `ci` field alone. A local path in the main folder's `origin` SHALL be read from the top of the main folder, as git reads it, and compared as the folder it names: a relative path and the absolute path git writes into the clone are the same origin.

No message SHALL show the user name or the password that an origin URL holds, in the helper's own text or in what it passes on from git.

The helper SHALL copy the main folder's `.claude/.idd/local.json` into `.claude/.idd/local.json` of the clone, the whole file byte for byte, so that a run in the clone reads the settings a run in the main folder reads: `ci`, `project_tests`, `pr_policy`, `verify_stop`, `merged_branch` and every other field. It SHALL do so only when every one of these holds. The list is closed; in every other case nothing is written, and a reader in the clone finds what it finds in any fresh clone.

1. `.claude`, `.claude/.idd` and `.claude/.idd/local.json` of the main folder are not symbolic links, belong to the user who runs the helper, and are not writable by group or others.
2. `local.json` is a regular file that git does not track, and neither folder holds a `.git` entry or is a submodule. Conditions 1 and 2 are the answer of `scripts/lib/configsource.py`, the check the CI gate asks for `ci.command`.
3. The file is at most 1 MiB and reads as a JSON object whose `ci`, when it has one, is an object.
4. In the clone, `.claude` and `.claude/.idd` are plain folders or absent, and `local.json` is neither tracked nor already there.
5. git ignores the path in the clone, asked there before the file is written and again after; a copy git would list SHALL be removed. A `.gitignore` of the repository that un-ignores the path wins over the clone's exclude file.

The copy SHALL be written so that the gate accepts it: not writable by group or others, in folders that are not writable by group or others, and ignored by git in the clone. The helper SHALL print one line on stderr that begins `config:` and says which case applied: `config: copied`, followed by the names of the top-level fields the file sets and never by a value; `config: none` (the main folder has no such file); `config: not copied` with the reason; or `config: kept` (a reused clone that already has the file).

Exit codes of `create` (closed list): `0` done; `2` usage (an issue number that is not a positive integer without a leading zero, a missing option, an unknown subcommand); `3` git could not do it (`<dir>` is not in a working tree, no `origin`, the clone or its submodules failed); `4` the place is taken by something the helper did not make for this issue and origin, or `.claude` or `.claude/worktrees` is a symbolic link. On `3` and `4` nothing is left at the place that was not there before, and stdout is empty. `list` and `cleanup` are separate subcommands with requirements of their own: `cleanup` exits `0` when it removed the clone or none was there, `2` on a usage error, `3` when git cannot read the repository or the folder could not be removed entirely, `4` as `create` does, and `5` when the clone is kept; `list` exits `0`, `2` or `3`. `create` SHALL NOT remove a clone, and nothing but `cleanup` SHALL.

`scripts/idd-clone.py in-clone --cwd <dir>` SHALL exit `0` and print the main folder when the git directory of the repository that holds `<dir>` carries the mark, and SHALL exit `1` in every other case, including a directory outside any repository.

#### Scenario: a clone is made for the second session

- **GIVEN** a main folder whose `origin` has one commit on `main`, and one more commit that exists only in the main folder
- **WHEN** `idd-clone.py create 488 --repo-root <main folder>` runs
- **THEN** it exits `0` and the last line of stdout is `<main folder>/.claude/worktrees/clone-488`
- **AND** that directory has a `.git` directory of its own, is on `main` at origin's commit, and `git worktree list` in the main folder shows one entry
- **AND** `git status` in the main folder shows nothing new

##### Example: what happens to the configuration

| `.claude/.idd/local.json` of the main folder | stderr line | `local.json` in the clone |
| --- | --- | --- |
| untracked, mode 600, sets `ci`, `github_repo`, `pr_policy` and `project_tests.test_command` | `config: copied …` naming those four fields | the same bytes; `project-test.py plan` in the clone prints that `test_command` |
| absent | `config: none …` | absent |
| untracked, sets `github_repo` and `project_tests.test_command`, no `ci` | `config: copied …` | the same bytes; the gate in the clone answers not-configured |
| any, and the clone of an earlier call has a `local.json` | `config: kept …` | the clone's file, unchanged |
| tracked by git | `config: not copied … tracked by git` | only the tracked file of the clone itself |
| mode 664 | `config: not copied … writable by group or others` | absent |
| a symbolic link, or `.claude/.idd` is one | `config: not copied … is a symbolic link` | absent |
| any, in a repository whose tracked `.gitignore` un-ignores the path | `config: not copied … git would not ignore …` | absent |
| not JSON, or a JSON list | `config: not copied … cannot be read as a JSON object` | absent |
| `{"ci":"make test"}` | `config: not copied … ci is not an object` | absent |

##### Example: what stops create

| Situation | Exit | At the place afterwards |
| --- | --- | --- |
| the main folder has no `origin` | 3 | nothing |
| `.claude/worktrees/clone-5` exists and holds an unrelated file | 4 | the file, unchanged |
| `.claude/worktrees/clone-5` is a clone of another origin, or has no mark | 4 | unchanged |
| `.claude/worktrees` is a symbolic link | 4 | nothing is written through the link |
| `origin` is `../origin.git`, and the clone of an earlier call is there | 0 | the same clone, reused |
| issue given as `0`, `-1`, `1x`, `01` or empty | 2 | nothing |

#### Scenario: the same call again reuses the directory

- **GIVEN** `idd-clone.py create 488` made `.claude/worktrees/clone-488`, and a file was added there since
- **WHEN** the same command runs again
- **THEN** it exits `0`, prints the same directory, and the added file is still there

#### Scenario: in-clone tells the clone from the main folder

- **WHEN** `idd-clone.py in-clone --cwd <dir>` runs in the clone, in a folder below it, in the main folder, and outside any repository
- **THEN** it exits `0` and prints the main folder for the first two, and exits `1` for the last two
