## MODIFIED Requirements

### Requirement: Asymmetric escalation at idd-implement Step 0.5

`idd-implement` Step 0.4 SHALL try to acquire the tree lock before resolving the working tree. If the lock is acquired (first-come or solo), the session SHALL stay on the main working tree and direct-commit as today, with no other directory created (zero tax, convention preserved). If the lock is held by another live session, the session SHALL self-escalate by invoking `scripts/idd-clone.py create <N> --repo-root <dir>` and run the issue in the standalone clone that helper prints. It SHALL NOT run the issue in a git linked worktree: Spectra run in a linked worktree writes into the main working tree, and the spec preflight stops there. The escalating session SHALL NOT wait for the lock holder to finish; it isolates immediately. When the helper exits non-zero or prints no directory, the session SHALL say so in one line and continue on the shared tree, as for a lock that could not be read (fail-open).

Every Spectra command of a run in the clone SHALL be given from inside the clone (`cd` to it first): the Spectra CLI has no directory option and reads and writes the repository of the current directory.

#### Scenario: solo session stays on main

- **WHEN** `idd-implement #N` starts and no live session holds the tree lock
- **THEN** the session acquires the lock and works on the main tree (direct-commit), creating no worktree and no clone

#### Scenario: concurrent session escalates itself

- **WHEN** `idd-implement #N` starts while another live session holds the tree lock
- **THEN** the session invokes `idd-clone.py create <N>` and runs in `.claude/worktrees/clone-<N>/`, a repository of its own, without waiting for the holder
- **AND** `spec-change.py preflight` in that directory does not answer `linked-worktree`

#### Scenario: the clone cannot be made

- **WHEN** `idd-clone.py create <N>` exits non-zero (the main folder has no origin, or something else is at the place)
- **THEN** the session prints the helper's reason and one warning line, and continues on the shared tree

##### Example: where Step 0.4 leaves the session

| `idd-tree-lock.sh acquire` exits | `idd-clone.py create` | The session works in |
| --- | --- | --- |
| 0 | not called | the main working tree |
| 3 | exits 0 and prints a directory | that directory, `.claude/worktrees/clone-<N>` |
| 3 | exits 3 (the main folder has no origin) | the main working tree, after a warning line |
| 4 | not called | the main working tree, after a warning line |

## ADDED Requirements

### Requirement: The standalone clone of an escalating session

`scripts/idd-clone.py create <N> --repo-root <dir>` SHALL make the directory `.claude/worktrees/clone-<N>` below the main working tree of the repository that holds `<dir>` (for a linked worktree, its main working tree), as a clone with a git directory of its own, made the way rest mode makes the directory of an issue: `git clone --reference-if-able <main folder> --dissociate` of the URL of the main folder's `origin`. The clone SHALL be on origin's default branch at the commit origin has; a commit that exists only in the main folder is not in it. The helper SHALL print the directory as the last line of stdout and everything else on stderr.

In the clone the helper SHALL set `user.name` and `user.email` to the main folder's values when it has them, SHALL add `.claude/.idd/state/`, `.claude/worktrees/`, `.claude/.idd/tree-lock*` and `.claude/.idd/local.json` to the clone's own exclude file, and SHALL write a mark in the clone's git directory that holds the issue number and the main folder. It SHALL make sure the main folder ignores `.claude/worktrees/` through the shared exclude writer, never through a tracked `.gitignore`.

A second call for the same issue SHALL reuse the directory when it carries the mark of that issue and its origin is the main folder's origin, and SHALL change nothing in it other than adding the configuration below when the clone has none.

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
| issue given as `0`, `-1`, `1x`, `01` or empty | 2 | nothing |

#### Scenario: the same call again reuses the directory

- **GIVEN** `idd-clone.py create 488` made `.claude/worktrees/clone-488`, and a file was added there since
- **WHEN** the same command runs again
- **THEN** it exits `0`, prints the same directory, and the added file is still there

#### Scenario: in-clone tells the clone from the main folder

- **WHEN** `idd-clone.py in-clone --cwd <dir>` runs in the clone, in a folder below it, in the main folder, and outside any repository
- **THEN** it exits `0` and prints the main folder for the first two, and exits `1` for the last two

### Requirement: Routing outcomes are not recorded in a standalone clone

`idd-verify` Step 5d and `idd-close` Step 4.5 SHALL NOT call `idd-route` when `idd-clone.py in-clone` exits `0` for the working tree the step would write `routing-stats.jsonl` in. Each SHALL then print one line that begins `routing outcome not recorded: this run is in a standalone clone`, and the verify report SHALL carry the same statement as one line. In every other directory, the directory of an issue in rest mode included, both steps SHALL behave as before.

#### Scenario: verify in the clone records nothing

- **GIVEN** `idd-route` is installed and the run is in `.claude/worktrees/clone-488`
- **WHEN** `idd-verify` reaches Step 5d
- **THEN** `idd-route` is not called, `.claude/.idd/routing-stats.jsonl` in the clone is unchanged, and one line says the outcome was not recorded

#### Scenario: close in the clone records nothing

- **GIVEN** `idd-route` is installed, the pull request of the issue is merged, and the run is in a clone that carries the mark
- **WHEN** the block of `idd-close` Step 4.5 runs
- **THEN** `idd-route` is not called and one line says the outcome was not recorded

#### Scenario: outside such a clone nothing changes

- **WHEN** the block of `idd-close` Step 4.5 runs in a clone without the mark, for an issue whose pull request is merged
- **THEN** `idd-route update-outcome` is called with `--outcome merged`, as before

##### Example: whether the close step records

| The block of Step 4.5 runs in | Pull request | `idd-route` |
| --- | --- | --- |
| a clone whose git directory carries the mark | merged | not called; stderr has the `routing outcome not recorded: this run is in a standalone clone` line |
| the same clone after the mark is removed | merged | `update-outcome --outcome merged` |
