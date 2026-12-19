## ADDED Requirements

### Requirement: The phases after idd-implement run where it worked

`idd-implement` SHALL print, as the last line of its output, whether it finished or stopped, `→ worked in: <directory> (branch <name>)` with the directory and the branch it worked in. Before Phase 4, `idd-all` SHALL give that directory to `close-stage.py handover --cwd <C> --issue <N> --to <D>`, and every later step (verify, CI, push, pull request, merge, close and the clean-up) SHALL use the `cwd` and `branch` it prints.

When `D` is `C`, the helper SHALL change nothing. When `D` is the standalone clone `idd-clone.py` made for issue `N` from the main folder that holds `C`, the helper SHALL move the run state and the unattended marker from `C` to `D`. The moved run state SHALL keep its creation time, its `run_id` and its flags; only its branch becomes the branch `D` is on, and the place of the CI results becomes the state folder of `D`.

The helper SHALL refuse with exit `4`, print nothing on stdout, and change nothing in exactly these cases, and no other case is inferred by similarity:

1. `D` is neither `C` nor the standalone clone made for `N` from that main folder.
2. The issue belongs to a rest run.
3. The run is part of a chain.
4. The run commits directly and `D` is on another branch than the run recorded, or it is any other run and `D` is not on `idd/<N>` or `idd/<N>-…`.
5. `D` holds a result of an earlier run that may record a merge.

`idd-all` SHALL then stop before verify, push nothing, and report the directory that holds the commits and the reason. Other exits: `0` done, `3` a file could not be written, `64` usage. `left_on` in the printed line names the branch the main folder is on; `idd-all` SHALL report it and SHALL NOT change that working tree, which another session holds.

#### Scenario: the run goes on in the clone

- **GIVEN** a run of #31 recorded in the main folder on `idd/31-a`, and `idd-implement` worked in `.claude/worktrees/clone-31` on `idd/31-b`
- **WHEN** `close-stage.py handover --cwd <main folder> --issue 31 --to <the clone>` runs
- **THEN** it exits `0` and prints the clone as `cwd` and `idd/31-b` as `branch`
- **AND** the run state is in the clone with the same `run_id` and creation time, and neither the run state nor the unattended marker is in the main folder

##### Example: where the phases after idd-implement run

| the run in the main folder | the directory given | result |
| --- | --- | --- |
| PR, on `idd/31-a` | the main folder | exit 0, `kept`, branch `idd/31-a` |
| PR, on `idd/31-a` | its clone, on `idd/31-b` | exit 0, `moved`, branch `idd/31-b` |
| PR | its clone, on `main` | exit 4 |
| PR, part of a chain | its clone, on `idd/31-b` | exit 4 |
| direct-commit on `main` | its clone, on `main` | exit 0, `moved` |
| direct-commit on `topic` | its clone, on `main` | exit 4 |
| PR | its clone, which holds a result with `merge_attempted` true and no merge confirmed | exit 4 |
| PR | the clone made for #31 from another main folder, or a directory that is no such clone | exit 4 |

## MODIFIED Requirements

### Requirement: The standalone clone of an escalating session

`scripts/idd-clone.py create <N> --repo-root <dir>` SHALL make the directory `.claude/worktrees/clone-<N>` below the main working tree of the repository that holds `<dir>` (for a linked worktree, its main working tree), as a clone with a git directory of its own, made the way rest mode makes the directory of an issue: `git clone --reference-if-able <main folder> --dissociate` of the URL of the main folder's `origin`. The clone SHALL be on origin's default branch at the commit origin has; a commit that exists only in the main folder is not in it. The helper SHALL print the directory as the last line of stdout and everything else on stderr.

In the clone the helper SHALL set `user.name` and `user.email` to the main folder's values when it has them, SHALL add `.claude/.idd/state/`, `.claude/worktrees/`, `.claude/.idd/tree-lock*` and `.claude/.idd/local.json` to the clone's own exclude file, and SHALL write a mark in the clone's git directory that holds the issue number and the main folder. It SHALL make sure the main folder ignores `.claude/worktrees/` through the shared exclude writer, never through a tracked `.gitignore`.

A second call for the same issue SHALL reuse the directory when it carries the mark of that issue and its origin is the main folder's origin, and SHALL change nothing in it other than adding the configuration below when the clone has none. A local path in the main folder's `origin` SHALL be read from the top of the main folder, as git reads it, and compared as the folder it names: a relative path and the absolute path git writes into the clone are the same origin.

No message SHALL show the user name or the password that an origin URL holds, in the helper's own text or in what it passes on from git.

The helper SHALL copy the `ci` field of the main folder's `.claude/.idd/local.json` into `.claude/.idd/local.json` of the clone, as a file that holds that field and nothing else, only when every one of these holds. The list is closed; in every other case nothing is written and the CI gate in the clone answers as it does in any fresh clone.

1. `.claude`, `.claude/.idd` and `.claude/.idd/local.json` of the main folder are not symbolic links, belong to the user who runs the helper, and are not writable by group or others.
2. `local.json` is a regular file that git does not track, and neither folder holds a `.git` entry or is a submodule.
3. The file reads as a JSON object whose `ci` is an object.
4. In the clone, `.claude` and `.claude/.idd` are plain folders or absent, and `local.json` is neither tracked nor already there.

The copy SHALL be written so that the gate accepts it: not writable by group or others, in folders that are not writable by group or others, and ignored by git in the clone. The helper SHALL print one line on stderr that begins `ci:` and says which case applied: `ci: copied`, `ci: none` (no file, or a file without a `ci` field), `ci: not copied` with the reason, or `ci: kept` (a reused clone that already has the file).

Exit codes (closed list): `0` done; `2` usage (an issue number that is not a positive integer without a leading zero, a missing option, an unknown subcommand); `3` git could not do it (`<dir>` is not in a working tree, no `origin`, the clone failed); `4` the place is taken by something the helper did not make for this issue and origin, or `.claude` or `.claude/worktrees` is a symbolic link. On `3` and `4` nothing is left at the place that was not there before, and stdout is empty.

`scripts/idd-clone.py in-clone --cwd <dir>` SHALL exit `0` and print the main folder when the git directory of the repository that holds `<dir>` carries the mark, and SHALL exit `1` in every other case, including a directory outside any repository.

#### Scenario: a clone is made for the second session

- **GIVEN** a main folder whose `origin` has one commit on `main`, and one more commit that exists only in the main folder
- **WHEN** `idd-clone.py create 488 --repo-root <main folder>` runs
- **THEN** it exits `0` and the last line of stdout is `<main folder>/.claude/worktrees/clone-488`
- **AND** that directory has a `.git` directory of its own, is on `main` at origin's commit, and `git worktree list` in the main folder shows one entry
- **AND** `git status` in the main folder shows nothing new

##### Example: what happens to the ci field

| `.claude/.idd/local.json` of the main folder | stderr line | `local.json` in the clone |
| --- | --- | --- |
| untracked, mode 600, `{"ci":{"mode":"local","command":"make test"},"pr_policy":"always"}` | `ci: copied …` | `{"ci":{"command":"make test","mode":"local"}}` |
| absent | `ci: none …` | absent |
| untracked, `{"github_repo":"owner/repo"}` | `ci: none …` | absent |
| tracked by git | `ci: not copied … it is tracked by git` | only the tracked file of the clone itself |
| mode 664 | `ci: not copied … writable by group or others` | absent |
| a symbolic link, or `.claude/.idd` is one | `ci: not copied … is a symbolic link` | absent |
| not JSON | `ci: not copied … cannot be read as a JSON object` | absent |
| `{"ci":"make test"}` | `ci: not copied … ci is not an object` | absent |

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
