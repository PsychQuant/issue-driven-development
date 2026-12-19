## MODIFIED Requirements

### Requirement: The standalone clone of an escalating session

`scripts/idd-clone.py create <N> --repo-root <dir>` SHALL make the directory `.claude/worktrees/clone-<N>` below the main working tree of the repository that holds `<dir>` (for a linked worktree, its main working tree), as a clone with a git directory of its own, made the way rest mode makes the directory of an issue: `git clone --reference-if-able <main folder> --dissociate` of the URL of the main folder's `origin`. The clone SHALL be on origin's default branch at the commit origin has; a commit that exists only in the main folder is not in it. The helper SHALL print the directory as the last line of stdout and everything else on stderr.

In the clone the helper SHALL set `user.name` and `user.email` to the main folder's values when it has them, SHALL add `.claude/.idd/state/`, `.claude/worktrees/`, `.claude/.idd/tree-lock*` and `.claude/.idd/local.json` to the clone's own exclude file, and SHALL write a mark in the clone's git directory that holds the issue number and the main folder. It SHALL make sure the main folder ignores `.claude/worktrees/` through the shared exclude writer, never through a tracked `.gitignore`.

A second call for the same issue SHALL reuse the directory when it carries the mark of that issue and its origin is the main folder's origin, and SHALL change nothing in it other than checking out a submodule that has no content (requirement "The standalone clone holds its submodules") and adding the configuration below when the clone has none. A local path in the main folder's `origin` SHALL be read from the top of the main folder, as git reads it, and compared as the folder it names: a relative path and the absolute path git writes into the clone are the same origin.

No message SHALL show the user name or the password that an origin URL holds, in the helper's own text or in what it passes on from git.

The helper SHALL copy the `ci` field of the main folder's `.claude/.idd/local.json` into `.claude/.idd/local.json` of the clone, as a file that holds that field and nothing else, only when every one of these holds. The list is closed; in every other case nothing is written and the CI gate in the clone answers as it does in any fresh clone.

1. `.claude`, `.claude/.idd` and `.claude/.idd/local.json` of the main folder are not symbolic links, belong to the user who runs the helper, and are not writable by group or others.
2. `local.json` is a regular file that git does not track, and neither folder holds a `.git` entry or is a submodule.
3. The file reads as a JSON object whose `ci` is an object.
4. In the clone, `.claude` and `.claude/.idd` are plain folders or absent, and `local.json` is neither tracked nor already there.

The copy SHALL be written so that the gate accepts it: not writable by group or others, in folders that are not writable by group or others, and ignored by git in the clone. The helper SHALL print one line on stderr that begins `ci:` and says which case applied: `ci: copied`, `ci: none` (no file, or a file without a `ci` field), `ci: not copied` with the reason, or `ci: kept` (a reused clone that already has the file).

Exit codes (closed list): `0` done; `2` usage (an issue number that is not a positive integer without a leading zero, a missing option, an unknown subcommand); `3` git could not do it (`<dir>` is not in a working tree, no `origin`, the clone or its submodules failed); `4` the place is taken by something the helper did not make for this issue and origin, or `.claude` or `.claude/worktrees` is a symbolic link. On `3` and `4` nothing is left at the place that was not there before, and stdout is empty.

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

### Requirement: Stale-lock reclaim by holder liveness

A session attempting to acquire a lock that is already present SHALL decide whether to reclaim it by judging whether the **holder is still alive**, never by judging whether the holder is **done**. When the recorded PID is valid, the decision SHALL follow this table, which is closed: there are only these five rows, and no other case may be inferred from them.

| Recorded PID | `pid_start` in the lock | Start time `ps` reads now | Holder |
| --- | --- | --- | --- |
| not a running process (`kill -0` fails) | any | not read | stale |
| running | missing or empty (old-format lock) | not read | live |
| running | present | `ps` fails or prints nothing | live |
| running | present | equal after whitespace normalization | live |
| running | present | different | stale (the PID was reused) |

An unknown start time SHALL NOT count as a different one. A stale lock SHALL be reclaimed atomically and acquisition SHALL succeed; a live holder SHALL make acquisition report held-by-live-other. `reclaim-stale` SHALL follow the same table. A heartbeat-TTL check MAY serve only as a backup when the PID cannot be verified; a lock SHALL NOT be reclaimed merely because the holder appears idle.

The recorded PID SHALL be a **persistent process that represents the holder's live session** (the harness shell, `$PPID`; with `--session-of`, as the requirement "A session recognizes its own lock whatever shell asks" states) — NOT the ephemeral pid of the short-lived lock helper subprocess (`$$`), which dies the instant `acquire` returns and would make every subsequent acquire reclaim the lock unconditionally (defeating isolation entirely). Acceptance fixtures SHALL exercise alive/dead holders using a **separate process whose lifetime the test controls**, not the always-alive test-runner pid, so the fixtures fail if the recorded pid is the ephemeral helper pid.

#### Scenario: dead holder's lock is reclaimed

- **WHEN** a session calls `acquire` and the existing lock's recorded PID is not a running process
- **THEN** the lock is reclaimed and the call returns 0 (acquired)

#### Scenario: live holder's lock is not reclaimed

- **WHEN** a session calls `acquire`, the existing lock's recorded PID is a running process, and its start time is the recorded one or cannot be compared
- **THEN** the call returns 3 (held by live other) and the lock is not reclaimed

#### Scenario: a reused PID does not keep a stale lock

- **WHEN** a session calls `acquire`, the existing lock's recorded PID is a running process, and `ps` reads a start time different from the lock's `pid_start`
- **THEN** the lock is reclaimed and the call returns 0 (acquired)

##### Example: acquire against a running recorded PID

| Lock's `pid_start` | `ps` reads now | `acquire` returns |
| --- | --- | --- |
| `Sun Jan 4 08:00:00 2026` | `Mon Jan  5 09:00:00 2026` | 0 (reclaimed) |
| `Mon Jan 5 09:00:00 2026` | `Mon Jan  5 09:00:00 2026` | 3 |
| `  Mon  Jan 5   09:00:00 2026 ` | `Mon Jan  5 09:00:00 2026` | 3 |
| no line | `Mon Jan  5 09:00:00 2026` | 3 |
| empty | `Mon Jan  5 09:00:00 2026` | 3 |
| `Sun Jan 4 08:00:00 2026` | `ps` fails | 3 |
| `Sun Jan 4 08:00:00 2026` | nothing | 3 |

#### Scenario: the recorded PID outlives the lock helper subprocess

- **WHEN** a session calls `acquire` without an explicit pid (taking the default)
- **THEN** the recorded PID is the invoking harness shell (`$PPID`), which is still alive after the lock helper subprocess has exited — never the helper's own ephemeral pid

### Requirement: Lock release at close and fail-open on lock-infra failure

`idd-close` SHALL release the tree lock held for the issue (in addition to the existing worktree garbage collection). If the lock directory cannot be created or written (lock-infra failure), the system SHALL fail open — proceed on the main working tree with a visible warning — and SHALL NOT hard-block work, because the lock is a convenience and the correctness backstop is the #184 merge-completeness gate.

#### Scenario: close releases the lock

- **WHEN** `idd-close #N` runs for a session that held the tree lock
- **THEN** the lock is released so a subsequent `acquire` on that repository returns 0

#### Scenario: lock-infra failure does not block work

- **WHEN** the lock directory cannot be written
- **THEN** the session proceeds on the main tree with a visible warning rather than aborting

#### Scenario: release reports the actual outcome

- **WHEN** `release` runs
- **THEN** stderr reports released, already free, or held by a different session
- **AND** a different holder's lock is preserved, with guidance to reuse the acquire `--id` (`--pid` is not an identity selector; what `--session-of` takes for the caller's own lock is in the requirement "A session recognizes its own lock whatever shell asks")
- **AND** a failed removal returns exit 4 with a diagnostic rather than success

##### Example: what release reports

| the lock | `release --id A` | stderr | afterwards |
| --- | --- | --- | --- |
| held by `A` | exit 0 | `released` | gone |
| held by `A`, asked with `--id B` | exit 0 | `held by A, not B` | there |
| absent | exit 0 | `already free` | absent |
| held by `A`, and it cannot be removed | exit 4 | `could not release` | there |
