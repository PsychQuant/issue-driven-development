# concurrent-session-tree-lock Specification

## Purpose

Defines the **shared-working-tree lock + asymmetric escalation** (`scripts/idd-tree-lock.sh`) that prevents FM-1 — concurrent IDD sessions in **separate terminals / `claude` instances** trampling one shared working tree (branch parking, same-file WIP mixing, `git status` races; ai_martech 2026-06-03 incident). The first session holds the tree for free (direct-commit, zero worktree tax); a later session that finds the lock held by a **live** holder self-escalates into a standalone clone made by `scripts/idd-clone.py` (#488; not a linked worktree, where Spectra writes into the main working tree). Liveness is judged by the holder's persistent session PID (`$PPID`, `kill -0`) — never by "is the holder done" (idle ≠ done). Governs: the atomic lock-file contract, the `idd-implement` Step 0.4 acquire-or-escalate decision, `idd-close` Step 6.8 release, stale-lock reclaim, and fail-open on lock-infra failure (the #184 merge-completeness gate is the correctness backstop). Same-instance sub-agent concurrency is the deferred Case A in `idd-worktree-isolation`.

## Requirements

### Requirement: Shared-working-tree lock

The system SHALL provide a lock over a repository's shared working tree at `.claude/.idd/tree-lock`, acquired and released by a helper (`scripts/idd-tree-lock.sh`). Acquisition SHALL be atomic so that two simultaneous starts cannot both win. The lock SHALL record the holder's session id, PID, a heartbeat timestamp, and the start time of the recorded PID, from one source: `start=proc:<boot id>:<ticks>`, the content of `/proc/sys/kernel/random/boot_id` and field 22 of `/proc/<pid>/stat` counted after the last `)` of that file, where both can be read, since the ticks count from the boot; otherwise `pid_start=`, as `ps -o lstart=` prints it with `LC_ALL=C` and `TZ=UTC0`, whitespace collapsed to single spaces and trimmed. The line of the source that was not used SHALL be empty, and both SHALL be empty when neither can be read. The value from `/proc` SHALL NOT be written into `pid_start=`: an earlier version of the helper compares that line with `ps` and would take the lock of a live holder. Both writers — the first acquire and the re-entrant refresh of a lock already held by the same id — SHALL write the same fields. Each field SHALL be its own `key=value` line, so that a reader that looks a field up by its line prefix is not affected by a field it does not know. The lock SHALL live under the gitignored `.claude/.idd/` namespace (tooling state), not under version control. Its local ignore rule SHALL be written through the canonical ignore-block writer to the common Git directory's `info/exclude`, never to tracked `.gitignore`. Existing host ignore rules, including exceptions for `local.json`, SHALL remain unchanged.

#### Scenario: two concurrent acquires yield exactly one winner

- **WHEN** two sessions call `acquire` on the same repository at the same time
- **THEN** exactly one acquire succeeds (the lock is held by that session) and the other reports the lock is held by a live other session

##### Example: acquire / held / release lifecycle

- **GIVEN** a repository with no tree lock
- **WHEN** session A calls `acquire`, then session B (a live process) calls `acquire`, then session A calls `release`, then session B calls `acquire`
- **THEN** A's first acquire returns 0 (acquired), B's first acquire returns 3 (held by live other), and after A releases, B's second acquire returns 0

#### Scenario: the lock records the holder's start time

- **WHEN** `acquire` writes the lock, first or as a re-entrant refresh
- **THEN** the lock holds `start=proc:<boot id>:<ticks>` with an empty `pid_start=` where `/proc/<pid>/stat` and the boot id can be read, and otherwise a `pid_start=` line with the normalized start time of the recorded PID, or an empty value when `ps` fails

##### Example: what pid_start holds

| `ps -o lstart=` for the recorded PID, without `/proc` | `pid_start=` written |
| --- | --- |
| `  Mon Jan  5 09:00:00 2026  ` | `Mon Jan 5 09:00:00 2026` |
| fails | empty |

##### Example: what the lock records where /proc can be read

| `/proc/<pid>/stat` | `start=` | `pid_start=` |
| --- | --- | --- |
| field 22 is 4711; the command name is `claude`, `my tool (v2) S 1`, `a) b`, or holds a newline and a `)` | `proc:<boot id>:4711` | empty |
| holds fewer than 22 fields, no `)`, or nothing | empty | what `ps` prints |
| field 22 is 4711; the boot id is missing, empty or no boot id | empty | what `ps` prints |


<!-- @trace
source: idd-540-tree-lock-pid-reuse
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/idd-tree-lock.sh
  - plugins/issue-driven-dev/references/worktree-isolation.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-tree-lock/test.sh
-->

---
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


<!-- @trace
source: idd-488-standalone-clone-isolation
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/agent-routing.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh
-->

---
### Requirement: The standalone clone of an escalating session

`scripts/idd-clone.py create <N> --repo-root <dir>` SHALL make the directory `.claude/worktrees/clone-<N>` below the main working tree of the repository that holds `<dir>` (for a linked worktree, its main working tree), as a clone with a git directory of its own, made the way rest mode makes the directory of an issue: `git clone --reference-if-able <main folder> --dissociate` of the URL of the main folder's `origin`. With `--dir <place>` the clone is at that path instead (requirement "The place of a standalone clone can be given"); everything else here holds for it too. The clone SHALL be on origin's default branch at the commit origin has; a commit that exists only in the main folder is not in it. The helper SHALL print the directory as the last line of stdout and everything else on stderr.

In the clone the helper SHALL set `user.name` and `user.email` to the main folder's values when it has them, SHALL add `.claude/.idd/state/`, `.claude/worktrees/`, `.claude/.idd/tree-lock*` and `.claude/.idd/local.json` to the clone's own exclude file, and SHALL write a mark in the clone's git directory that holds the issue number and the main folder, and the place when it was given. It SHALL make sure the main folder ignores `.claude/worktrees/` through the shared exclude writer, never through a tracked `.gitignore`.

A second call for the same issue SHALL reuse the directory when it carries the mark of that issue and of this main folder and its origin is the main folder's origin (at the usual place also when the main folder its mark names is gone: the main folder was moved), and SHALL change nothing in it other than checking out a submodule that has no content (requirement "The standalone clone holds its submodules") and adding the configuration below when the clone has none. A configuration file the clone already has is kept as it is, also one that an earlier version of the helper wrote with the `ci` field alone. A local path in the main folder's `origin` SHALL be read from the top of the main folder, as git reads it, and compared as the folder it names: a relative path and the absolute path git writes into the clone are the same origin.

No message SHALL show the user name or the password that an origin URL holds, in the helper's own text or in what it passes on from git.

The helper SHALL copy the main folder's `.claude/.idd/local.json` into `.claude/.idd/local.json` of the clone, the whole file byte for byte, so that a run in the clone reads the settings a run in the main folder reads: `ci`, `project_tests`, `pr_policy`, `verify_stop`, `merged_branch` and every other field. It SHALL do so only when every one of these holds. The list is closed; in every other case nothing is written, and a reader in the clone finds what it finds in any fresh clone.

1. `.claude`, `.claude/.idd` and `.claude/.idd/local.json` of the main folder are not symbolic links, belong to the user who runs the helper, and are not writable by group or others.
2. `local.json` is a regular file that git does not track, and neither folder holds a `.git` entry or is a submodule. Conditions 1 and 2 are the answer of `scripts/lib/configsource.py`, the check the CI gate asks for `ci.command`.
3. The file is at most 1 MiB and reads as a JSON object whose `ci`, when it has one, is an object.
4. In the clone, `.claude` and `.claude/.idd` are plain folders or absent, and `local.json` is neither tracked nor already there.
5. git ignores the path in the clone, asked there before the file is written and again after; a copy git would list SHALL be removed. A `.gitignore` of the repository that un-ignores the path wins over the clone's exclude file.

The copy SHALL be written so that the gate accepts it: not writable by group or others, in folders that are not writable by group or others, and ignored by git in the clone. The helper SHALL print one line on stderr that begins `config:` and says which case applied: `config: copied`, followed by the names of the top-level fields the file sets and never by a value; `config: none` (the main folder has no such file); `config: not copied` with the reason; or `config: kept` (a reused clone that already has the file).

Exit codes of `create` (closed list): `0` done; `2` usage (an issue number that is not a positive integer without a leading zero, a missing option, an unknown subcommand); `3` git could not do it (`<dir>` is not in a working tree, no `origin`, the clone or its submodules failed); `4` the place is taken by something the helper did not make for this issue and origin, or `.claude` or `.claude/worktrees` is a symbolic link, or the issue has or got a clone elsewhere, or its recorded clone is not there now, or a place given with `--dir` is refused. On `3` and `4` nothing is left at the place that was not there before, and stdout is empty. `list` and `cleanup` are separate subcommands with requirements of their own: `cleanup` exits `0` when it removed the clone or none was there, `2` on a usage error, `3` when git cannot read the repository or the folder could not be removed entirely, `4` as `create` does, and `5` when the clone is kept; `list` exits `0`, `2` or `3`. `create` SHALL NOT remove a clone, and nothing but `cleanup` SHALL.

`scripts/idd-clone.py in-clone --cwd <dir>` SHALL exit `0` and print the main folder when the git directory of the repository that holds `<dir>` carries the mark, and SHALL exit `1` in every other case, including a directory outside any repository. With `--issue <N>` it SHALL exit `0` only when `<dir>` is the top of the clone of issue `<N>` and that clone is where `create` put it.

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


<!-- @trace
source: idd-856-fix1
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/lib/configcopy.py
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh
-->

---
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

<!-- @trace
source: idd-488-standalone-clone-isolation
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/agent-routing.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh
-->

---
### Requirement: Stale-lock reclaim by holder liveness

A session attempting to acquire a lock that is already present SHALL decide whether to reclaim it by judging whether the **holder is still alive**, never by judging whether the holder is **done**. When the recorded PID is valid, the decision SHALL follow this table, which is closed: there are only these five rows, and no other case may be inferred from them.

| Recorded PID | Start time in the lock (`start=` or `pid_start=`) | Start time read now from the same source | Holder |
| --- | --- | --- | --- |
| not a running process (`kill -0` fails) | any | not read | stale |
| running | none (old-format lock) | not read | live |
| running | present | the source gives nothing | live |
| running | present | equal after whitespace normalization | live |
| running | present | different | stale (the PID was reused) |

An unknown start time SHALL NOT count as a different one. A value SHALL be compared only with a value of the same source, `start=proc:…` with `/proc` and `pid_start=` with `ps`; when the source of the recorded value gives nothing now, the start time is unknown, whatever the other source says. A stale lock SHALL be reclaimed atomically and acquisition SHALL succeed; a live holder SHALL make acquisition report held-by-live-other. `reclaim-stale` SHALL follow the same table. A heartbeat-TTL check MAY serve only as a backup when the PID cannot be verified; a lock SHALL NOT be reclaimed merely because the holder appears idle.

The recorded PID SHALL be a **persistent process that represents the holder's live session** (the harness shell, `$PPID`; with `--session-of`, as the requirement "A session recognizes its own lock whatever shell asks" states) — NOT the ephemeral pid of the short-lived lock helper subprocess (`$$`), which dies the instant `acquire` returns and would make every subsequent acquire reclaim the lock unconditionally (defeating isolation entirely). Acceptance fixtures SHALL exercise alive/dead holders using a **separate process whose lifetime the test controls**, not the always-alive test-runner pid, so the fixtures fail if the recorded pid is the ephemeral helper pid.

#### Scenario: dead holder's lock is reclaimed

- **WHEN** a session calls `acquire` and the existing lock's recorded PID is not a running process
- **THEN** the lock is reclaimed and the call returns 0 (acquired)

#### Scenario: live holder's lock is not reclaimed

- **WHEN** a session calls `acquire`, the existing lock's recorded PID is a running process, and its start time is the recorded one or cannot be compared
- **THEN** the call returns 3 (held by live other) and the lock is not reclaimed

#### Scenario: a reused PID does not keep a stale lock

- **WHEN** a session calls `acquire`, the existing lock's recorded PID is a running process, and the source of the lock's start time gives a different one now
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

##### Example: acquire where the two sources differ

| The lock records | `/proc` reads now | `ps` reads now | `acquire` returns |
| --- | --- | --- | --- |
| `start=proc:<this boot>:4711` | 4711 | any | 3 |
| `start=proc:<this boot>:4710` | 4711 | any | 0 (reclaimed) |
| `start=proc:<another boot>:4711` | 4711 | any | 0 (reclaimed) |
| `start=proc:<another boot>:4711` | 4711, and no boot id | any | 3 |
| `start=proc:<this boot>:4710` | nothing | `Mon Jan  5 09:00:00 2026` | 3 |
| `pid_start=Mon Jan 5 09:00:00 2026` | 4711 | `Mon Jan  5 09:00:00 2026` | 3 |
| `pid_start=Sun Jan 4 08:00:00 2026` | 4711 | `Mon Jan  5 09:00:00 2026` | 0 (reclaimed) |
| `pid_start=Sun Jan 4 08:00:00 2026` | 4711 | fails | 3 |

#### Scenario: the recorded PID outlives the lock helper subprocess

- **WHEN** a session calls `acquire` without an explicit pid (taking the default)
- **THEN** the recorded PID is the invoking harness shell (`$PPID`), which is still alive after the lock helper subprocess has exited — never the helper's own ephemeral pid


<!-- @trace
source: idd-842-standing-requirements
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/lib/unattended-state.sh
  - plugins/issue-driven-dev/scripts/catch-up.sh
  - plugins/issue-driven-dev/references/unattended-contract.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/claim-tree/test.sh
  - plugins/issue-driven-dev/scripts/tests/unattended-state/test.sh
-->

---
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

<!-- @trace
source: idd-842-standing-requirements
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/lib/unattended-state.sh
  - plugins/issue-driven-dev/scripts/catch-up.sh
  - plugins/issue-driven-dev/references/unattended-contract.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/claim-tree/test.sh
  - plugins/issue-driven-dev/scripts/tests/unattended-state/test.sh
-->

---
### Requirement: The phases after idd-implement run where it worked

`idd-implement` SHALL print, as the last line of its output, whether it finished or stopped, `→ worked in: <directory> (branch <name>)` with the directory and the branch it worked in. Before Phase 4, `idd-all` SHALL give that directory to `close-stage.py handover --cwd <C> --issue <N> --to <D>`, and every later step (verify, CI, push, pull request, merge, close and the clean-up) SHALL use the `cwd` and `branch` it prints.

When `D` is `C`, the helper SHALL change nothing. When `D` is the standalone clone `idd-clone.py` made for issue `N` from the main folder that holds `C`, the helper SHALL move the run state and the unattended marker from `C` to `D`. The moved run state SHALL keep its creation time, its `run_id` and its flags; only its branch becomes the branch `D` is on, and the place of the CI results becomes the state folder of `D`.

The helper SHALL refuse with exit `4`, print nothing on stdout, and change nothing in exactly these cases, and no other case is inferred by similarity:

1. `D` is neither `C` nor the standalone clone made for `N` from that main folder.
2. The issue belongs to a rest run.
3. The run is part of a chain.
4. The run commits directly and `D` is on another branch than the run recorded, or it is any other run and `D` is not on `idd/<N>` or `idd/<N>-…`.
5. The branch `C` is on has commits that are neither on origin's default branch nor in the branch of `D`: verify would not see them.
6. `D` holds a result of an earlier run that may record a merge.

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
| PR, on `idd/31-a` with a commit that is not on origin | its clone, which does not hold that commit | exit 4 |
| PR | its clone, which holds a result with `merge_attempted` true and no merge confirmed | exit 4 |
| PR | the clone made for #31 from another main folder, or a directory that is no such clone | exit 4 |

<!-- @trace
source: idd-488-fix2
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh
-->

---
### Requirement: The clone of an issue is removed only when nothing in it would be lost

`scripts/idd-clone.py cleanup <N> --repo-root <dir>` SHALL remove `<main folder>/.claude/worktrees/clone-<N>` only when every one of the following holds. The list is closed: a case that is not on it, and a value that cannot be read, SHALL keep the folder, and no case SHALL be added by likeness. The command SHALL have no option that removes a folder which fails one of them.

1. The place is reached through no symbolic link, is a folder with a git directory of its own, and that git directory holds the mark `create` wrote for issue `<N>` and for this main folder, with the origin of the main folder. Otherwise the command SHALL exit 4, print nothing on stdout and remove nothing.
2. Neither `<dir>` nor the directory the command runs in is inside the clone, and the command takes the tree lock of the clone (`scripts/idd-tree-lock.sh acquire`, with its own process as the holder) and holds it until it has removed the folder or decided to keep it, so that a session that starts in the clone meanwhile is refused. A lock of a live session, or a lock that cannot be taken, SHALL keep the folder; a lock whose holder is gone is reclaimed by the acquire.
3. HEAD names a branch; no merge, rebase, cherry-pick, revert or bisect is under way; `git stash list` is empty; the clone has no linked worktree of its own and no submodule that was checked out.
4. `git status`, asked for every untracked file, shows no change and no untracked file. A file git ignores SHALL NOT count, except under `.claude/`: there `.claude/worktrees` SHALL be empty, and `.claude/.idd` SHALL hold nothing but what this closed list names, because everything else IDD keeps there (the correction archive of `/idd-edit --correct`, attachments, run state, logs) exists only in that folder: `local.json` with the same bytes as the main folder's own; the tree lock files (`tree-lock*`); `verify-engine/`, the copy of the workflow engine that `verify-round.py engine-copy` makes again; and, in `state/`, CI gate results named `idd-ci-gate-<full commit id>.json`. The folder `idd-discarded-changes` in the git directory of the clone, where `scripts/leftover-change.py` keeps a change that `idd-plan` discarded, SHALL be absent or empty; otherwise the reason SHALL name what is in it. No file below a `.claude/.idd/attachments/` folder of a subdirectory SHALL be there that git does not track, ignored or not: a run with `--cwd <subdirectory>` keeps attachments there, and the reason SHALL name each. A symbolic link at `.claude`, `.claude/.idd` or `.claude/worktrees` SHALL keep the folder.
5. A fetch of origin's branches and tags into a namespace of this run (`refs/idd-clone-cleanup/<run>/`), with pruning, tag following and the remote-tracking refspec switched off, and `git ls-remote origin` both succeed, and every ref of the clone other than origin's remote-tracking refs is on origin: a ref of origin that is on this machine reaches its commit, or origin has a ref that names exactly that commit. The fetch SHALL NOT prune, move or overwrite a ref the clone had (`fetch.prune` and `fetch.pruneTags` of the clone do not apply), and the namespace SHALL be removed before step 6.
6. Read again after step 5, HEAD, every ref and the stash, the index, `git status` and what is under `.claude/.idd`, `.claude/worktrees` and the `idd-discarded-changes` of the git directory, and the attachments of step 4 in subdirectories, are what they were before step 3 (the lock files and the namespace of step 5 left out). Any difference SHALL keep the folder, with the reason that it changed while it was checked.

`<dir>` MAY be the main folder, a linked worktree of it, or a clone `create` made; from a clone the main folder SHALL be the one its mark names. When no folder is at the place the command SHALL print `absent <path>` and exit 0. When the clone is removed it SHALL print `removed <path>` and exit 0, and SHALL leave nothing else in `.claude/worktrees`. When the clone is kept it SHALL print `kept <path>`, exit 5, and print each reason on stderr.

#### Scenario: a clone whose commits are on origin

- **GIVEN** the clone of issue 7, clean, on a branch whose commits were pushed
- **WHEN** `idd-clone.py cleanup 7` runs from the main folder
- **THEN** the folder is gone, stdout is `removed` and its path, and the exit code is 0

#### Scenario: a clone with work that is nowhere else

- **GIVEN** the clone of issue 7 with a commit that was not pushed
- **WHEN** `idd-clone.py cleanup 7` runs from the main folder
- **THEN** the folder is still there, stdout is `kept` and its path, the exit code is 5, and stderr names the branch and the number of commits

##### Example: when cleanup removes the clone

| In the clone of #7 | Exit | stdout | Folder afterwards |
| --- | --- | --- | --- |
| nothing of its own | 0 | `removed …` | gone |
| only files git ignores (the copied `local.json`, build output) | 0 | `removed …` | gone |
| a branch whose commits are on a branch of origin | 0 | `removed …` | gone |
| a branch deleted on origin whose tip `refs/pull/3/head` of origin names | 0 | `removed …` | gone |
| a branch deleted on origin that no ref of origin names | 5 | `kept …` | there |
| an untracked file; a changed tracked file; a staged change | 5 | `kept …` | there |
| a commit on the default branch that was not pushed; another local branch with commits of its own; a pushed branch with one more commit | 5 | `kept …` | there |
| a tag on a commit origin does not have | 5 | `kept …` | there |
| a stash | 5 | `kept …` | there |
| a detached HEAD | 5 | `kept …` | there |
| a linked worktree of its own; a merge under way; a checked-out submodule | 5 | `kept …` | there |
| origin cannot be fetched | 5 | `kept …` | there |
| the tree lock of a live session | 5 | `kept …` | there |
| the tree lock of a session that is gone | 0 | `removed …` | gone |
| a session that asks for the tree lock while cleanup runs | 0 (that session's acquire exits 3) | `removed …` | gone |
| an untracked file, or a new branch, written while origin is asked | 5 | `kept …` | there |
| a tag on a commit origin does not have, with `fetch.prune` and `fetch.pruneTags` set; no ref of the clone changes | 5 | `kept …` | there |
| an ignored correction archive, attachments, or another file under `.claude/.idd/state/`; a `local.json` that differs from the main folder's | 5 | `kept …` | there |
| an ignored attachment in `packages/x/.claude/.idd/attachments/`, there before or written while origin is asked | 5 | `kept …` | there |
| a discarded change in `idd-discarded-changes` of its git directory | 5 | `kept …` | there |
| under `.claude/.idd` only a CI gate result and `verify-engine/` | 0 | `removed …` | gone |
| `--repo-root` is the clone; or the command runs in a folder of the clone | 5 | `kept …` | there |
| no mark; a mark for another issue or another main folder; another origin | 4 | empty | there |
| the place is a symbolic link; `.claude/worktrees` is one; a plain folder is at the place | 4 | empty | untouched |
| no folder at the place (`cleanup 99`) | 0 | `absent …` | — |

---
### Requirement: The clones of a repository can be listed

`scripts/idd-clone.py list --repo-root <dir>` SHALL print one tab-separated line for each clone `create` made for the main folder, those at the usual place ordered by folder name, then those at a place given with `--dir`, by issue number: `#<N>`, the directory, the branch, `changes=<entries of git status that are not untracked files>+<untracked files git does not ignore>`, `unpushed=<commits reachable from HEAD or a local branch that no remote-tracking ref reaches>`, and notes. It SHALL only read: it SHALL NOT fetch, and SHALL change no ref of a clone. A folder under `.claude/worktrees` that `create` did not make (a linked worktree, a folder without the mark) SHALL NOT be listed. With no clone it SHALL print nothing and exit 0.

#### Scenario: two clones

- **GIVEN** the clones of issues 5 and 12 under one main folder
- **WHEN** `idd-clone.py list` runs from the main folder or from inside one of the clones
- **THEN** it prints one line for each

##### Example: what list says about each clone

| Clone | `changes=` | `unpushed=` |
| --- | --- | --- |
| #5: one changed tracked file and one untracked file, no commit of its own | `1+1` | `0` |
| #12: a clean tree, on `idd/12-x`, one commit that was not pushed | `0+0` | `1` |
| a folder `clone-77` without a git directory, and a linked worktree `idd-3` | not listed | not listed |


<!-- @trace
source: idd-836-clone-list-cleanup
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/idd-workdirs.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/workdirs.py
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/references/working-tree-writers.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-clone-cleanup/test.sh
-->

---
### Requirement: idd-close removes the clone of the issue when it can

After `idd-close` closed issue `#N`, its Step 6.7 SHALL call `idd-clone.py cleanup <N>` with the directory of the run, before the worktree cleanup: the clone can be in the worktree of the issue, and while it is there that worktree stays (requirement "Another repository in a folder keeps the folder"). The call SHALL be best-effort: the step SHALL end with exit 0 whether the clone was removed, kept or absent, and when the helper is missing; a clone that is kept SHALL be reported with the helper's reasons and SHALL NOT be reported as removed.

#### Scenario: the clone holds an untracked file at the close

- **GIVEN** issue 7 has a clone with an untracked file
- **WHEN** the clone block of Step 6.7 runs from the main folder
- **THEN** the block ends with exit 0, the clone is still there, and the output names the untracked file as the reason

##### Example: the clone at the close

| Clone of #7 | Helper | Block exit | Clone afterwards |
| --- | --- | --- | --- |
| clean, everything on origin | present | 0 | gone |
| holds an untracked file | present | 0 | there, the reason is shown |
| clean | missing | 0 | there |
| clean, in the worktree `idd-7` | present | 0 | gone, and the worktree after it |

<!-- @trace
source: idd-836-clone-list-cleanup
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/idd-workdirs.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/workdirs.py
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/references/working-tree-writers.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-clone-cleanup/test.sh
-->

---
### Requirement: A session recognizes its own lock whatever shell asks

`idd-implement` and `idd-close` SHALL name themselves to the lock helper with `--session-of "$PPID"`. The helper SHALL take the id from the first of these that is usable (closed list): `IDD_SESSION_ID`; `session-` followed by `CLAUDE_CODE_SESSION_ID`; `tree-` followed by the pid. It SHALL take the pid from `CLAUDE_PID` when that names a live process, and otherwise from the option's value when `ps` names that process `claude`, `node` or `bun`. Any other process may be a shell that ends with the command: the lock then SHALL record no pid, and its age decides whether it is stale, as for any lock whose pid cannot be verified. A caller with no such pid, no `IDD_SESSION_ID` and no `CLAUDE_CODE_SESSION_ID` SHALL take no lock: `acquire` returns 3 when a live session holds it and 4 otherwise, so that the caller is never stopped by its own earlier call.

With `--session-of`, a lock SHALL belong to the caller when its holder is the caller's id. When `IDD_SESSION_ID` is not set it SHALL also belong to the caller when it records the caller's pid and the caller's start time; a start time that is missing or cannot be read SHALL NOT count as equal. `acquire` SHALL return 0 for a lock that belongs to the caller, and `release` SHALL remove it. `mine` SHALL exit 0 for such a lock and 1 for any other or for none, whether or not its holder still lives, and SHALL change nothing. `--id` and `--pid` without `--session-of` SHALL behave as before.

#### Scenario: the second call of a session runs in a shell of its own

- **WHEN** a session that holds the lock runs the same `acquire` again from a script, where `$PPID` is another process
- **THEN** it returns 0 and the session stays on the shared tree

##### Example: who a lock belongs to

| the lock was written by | the caller | `acquire` returns |
| --- | --- | --- |
| process A, session s1 | process A, session s1, from another shell | 0 |
| process A, session s1 | process B, session s2 | 3 |
| process A, session s1 | process A, session s9 | 0 |
| process A as `tree-<A>` | process A, session s1 | 0 |
| process A, id `A` | process A with `IDD_SESSION_ID=B` | 3 |
| process A, without a start time | process A, session s1 | 3 |
| session s1 from a wrapper shell, no live `CLAUDE_PID` (no pid recorded) | process B, session s2 | 3 |
| the same | session s1 again | 0 |
| nobody | a caller that cannot be named | 4, and no lock is written |
| process B, session s2 | a caller that cannot be named | 3 |

<!-- @trace
source: idd-680-session-identity
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/cross-repo-cwd.md
  - .github/workflows/tests.yml
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/scripts/idd-tree-lock.sh
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-tree-lock/test.sh
  - plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh
  - plugins/issue-driven-dev/scripts/tests/skill-abort-defined/test.sh
-->

---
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


<!-- @trace
source: idd-842-folder-before-branch
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/scripts/claim-tree.sh
  - plugins/issue-driven-dev/scripts/idd-clone.py
tests:
  - plugins/issue-driven-dev/scripts/tests/claim-tree/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
-->

---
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

<!-- @trace
source: idd-842-folder-before-branch
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/scripts/claim-tree.sh
  - plugins/issue-driven-dev/scripts/idd-clone.py
tests:
  - plugins/issue-driven-dev/scripts/tests/claim-tree/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
-->

---
### Requirement: The place of a standalone clone can be given

`scripts/idd-clone.py create <N> --repo-root <dir> --dir <place>` SHALL make the clone of issue `<N>` at the path `<place>`, so that a session that may write only in its own worktree can have one. `<place>` is the clone itself, not the folder above it; the folders above it SHALL be made when they are not there, and when no clone is made the empty ones it made SHALL be removed again. The helper SHALL write no file in the working tree of the main folder then. In the git directory the worktrees share it SHALL write the exclude rules it writes anyway, the record of the place, `idd-clone-places`, and an empty lock file, `idd-clone-lock`. The helper SHALL use and print the real path.

Two kinds of place SHALL be taken (a closed list), besides the usual one:

1. a path outside every git repository;
2. `.claude/worktrees/clone-<N>` of a linked worktree of this repository, when git ignores it there and the worktree is not inside a clone `create` made.

It SHALL refuse with exit `4`, and make no clone, in exactly these cases:

1. The place is of neither kind, or it cannot be told whether it is in a git repository.
2. Something is at the place that is not the clone of issue `<N>` made for this main folder. A clone made for another checkout of the same origin is not, and nothing SHALL be written into it.
3. The issue has a clone at another place, also one that another session made while this one was cloning. The message SHALL name it. The record SHALL be read again, written, and the clone moved to its place under one lock, so that of two sessions with different places one gets the clone and the other this answer.
4. The recorded clone is not at its place now, and is not at `<place>` either. This holds without `--dir` too. The folder may be away for the moment or moved, with commits that are nowhere else, so the message SHALL say where it was put, how to take back a clone that was moved, and the command that forgets the record. No clone SHALL be made at another place meanwhile.

A clone that was moved by hand SHALL be taken back by `create` with `--dir <where it is now>` (at the usual place also without `--dir`): the record and the mark then name the new place.

While the clone is at the recorded place, `create` without `--dir`, `cleanup`, `list` and `idd-workdirs.py list` SHALL find it, and every requirement that names `<main folder>/.claude/worktrees/clone-<N>` as the place of the clone SHALL be read with the recorded place instead, the conditions for its removal unchanged. When nothing is at the recorded place, `cleanup` SHALL say on stderr where the clone was put and look at the usual place. It SHALL remove the record only when the clone it removed was at the recorded place. A record that cannot be read SHALL stop `create`, `cleanup` and `list` with exit `3`, and SHALL never be read as "there is no clone"; `idd-workdirs.py list` SHALL go on with a `note:` line.

#### Scenario: A session that may write only in its worktree

- **GIVEN** a linked worktree, and a session that was told not to write into the main folder
- **WHEN** it runs `idd-clone.py create 9 --repo-root <worktree> --dir <worktree>/.claude/worktrees/clone-9`
- **THEN** the clone is there with the main folder's `.claude/.idd/local.json`, `git status` in the worktree shows nothing, and the main folder has no `clone-9`
- **AND** `idd-clone.py cleanup 9 --repo-root <main folder>` removes it once nothing in it would be lost

##### Example: what create does with a given place

| `--dir` | the issue has a clone | exit | the clone is at |
| --- | --- | --- | --- |
| `.claude/worktrees/clone-<N>` of a linked worktree | no | 0 | the given place |
| the same again, or no `--dir` | at the given place | 0 | the given place, reused |
| another place | at the given place, or at the usual one | 4 | where it was |
| a place, while another session clones for the same issue and is done first | there by then | 4 | where the other session put it, recorded |
| none, the recorded place or another one | recorded, and not there now | 4 | nowhere; the record stays |
| where it was moved to by hand | recorded, and moved | 0 | the new place, recorded, with what was in it |
| none | recorded, and moved to the usual place | 0 | the usual place, no longer recorded |
| the usual place | no | 0 | the usual place, not recorded |
| outside every repository, in folders that are not there | no | 0 | the given place |
| outside every repository, in folders that are not there, and git cannot clone | no | 3 | nowhere, the folders are gone again |
| below a symbolic link | no | 0 | the real path |
| another ignored path of a worktree; a path git shows there; a path in a git directory, a bare repository, another checkout, or a clone (also in a linked worktree inside one) | no | 4 | nowhere |
| `.claude/worktrees/clone-<N>` of a linked worktree that does not ignore it | no | 4 | nowhere |
| a folder that is no clone | no | 4 | nowhere, the folder is untouched |
| the clone another checkout of the same origin made for its issue `<N>` | no | 4 | nowhere, that clone is untouched |
| empty | no | 2 | nowhere |

##### Example: what finds a clone at a given place

| the clone of #7, put at a given place | command | result |
| --- | --- | --- |
| there | `list`, from the main folder or from inside it | its line |
| there, clean, everything on origin | `cleanup 7` | exit 0, removed, no record left |
| there, with an untracked file | `cleanup 7` | exit 5, kept |
| not there now | `cleanup 7` | exit 0, `absent`, and where it was put; the record stays |
| not there now, and a clone of #7 at the usual place | `cleanup 7` | exit 0, that one is removed; the record stays |
| there, without the mark; or behind a symbolic link by now | `cleanup 7` | exit 4, untouched |
| there, and the record cannot be read | `cleanup 7` | exit 3, stdout empty |

---
### Requirement: Another repository in a folder keeps the folder

Neither `idd-clone.py cleanup <N>` nor `idd-worktree.sh cleanup <N>` without `--force` SHALL remove a folder below which another git repository lies that may hold something no other place has: git says nothing of a repository in an ignored folder, and it goes with the folder. Both SHALL look for them on the disk, whatever the record of the given places says, with one reading (`nested_repositories` in `scripts/lib/workdirs.py`), and print the path and the reason of each on stderr. `idd-clone.py cleanup` SHALL keep the clone with exit `5`, in addition to the conditions of the requirement "The clone of an issue is removed only when nothing in it would be lost", and SHALL look again before it removes it. `idd-worktree.sh cleanup` SHALL exit `7`, and `1` when it cannot tell.

Every repository SHALL count, and every folder that cannot be read, except these (a closed list):

1. a repository with a `.git` folder that git can read, not directly below a `.claude/worktrees`, without the mark of `idd-clone.py`, without linked worktrees and submodules of its own, whose `git status` shows nothing and whose HEAD and every ref a remote-tracking ref reaches (a package that a build checked out);
2. a bare repository that is a mirror (`remote.origin.mirror`), which is how a package manager keeps its cache.

`idd-clone.py cleanup` SHALL also keep a clone that is itself the main folder of a clone that is there (its own record of given places).

#### Scenario: A clone with another repository in it

- **GIVEN** the clone of issue 7, clean, with everything on origin, and in its ignored `build/` a repository with a commit that was not pushed
- **WHEN** `idd-clone.py cleanup 7` runs from the main folder
- **THEN** both are still there, the exit code is 5, and stderr names `build/` and the repository in it

##### Example: which repositories keep the folder around them

| below the folder | the clone of #7, `idd-clone.py cleanup 7` | a worktree, `idd-worktree.sh cleanup <N>` |
| --- | --- | --- |
| a clone made with `idd-clone.py` | exit 5, both there | exit 7, both there; also after `git worktree move`, and when the record cannot be read |
| a repository with a commit no remote-tracking ref reaches | exit 5, both there | exit 7, both there |
| the same on a detached HEAD or in a stash; an untracked file in it | exit 5, both there | — |
| a linked worktree of the main folder; a `.git` folder git cannot read; a bare repository that is no mirror | exit 5, both there | — |
| a repository that appears while origin is asked | exit 5, both there | — |
| a repository with nothing of its own | — | exit 0, gone |
| a mirror and a checkout of it with nothing of its own | exit 0, gone | — |
| none; the clone is the main folder of a clone elsewhere | exit 5, there | — |

---
### Requirement: The git hooks of the main folder in the clone of an issue

`git clone` copies neither `core.hooksPath`, which is in the local configuration, nor the files in the git directory, and git prints nothing when there is no hook: a push from the clone looks the same as one whose `pre-push` passed. `scripts/idd-clone.py create` SHALL therefore set `core.hooksPath` in the clone where the clone can run the same hooks, and SHALL say in one line what holds in every case.

A hook is an executable file in the folder git reads hooks from (`core.hooksPath`, else `hooks` in the git directory) whose name is one of this closed list: `applypatch-msg`, `commit-msg`, `post-applypatch`, `post-checkout`, `post-commit`, `post-index-change`, `post-merge`, `post-rewrite`, `pre-applypatch`, `pre-auto-gc`, `pre-commit`, `pre-merge-commit`, `pre-push`, `pre-rebase`, `prepare-commit-msg`, `reference-transaction`, `sendemail-validate`. An empty `core.hooksPath` turns the hooks off. Hooks that a newer git reads from the configuration (`hook.<name>.command`) SHALL NOT be looked at. A hook of the main folder runs in another folder when git finds one of the same name there and either both folders have the same `core.hooksPath` or the two files have the same content.

In a clone that it makes, `create` SHALL set `core.hooksPath` to the value of the main folder, as it is written there, only when every one of these holds. The list is closed; otherwise it SHALL set nothing.

1. The main folder has a value, and git does not give the clone the same one already (a global setting does).
2. The value is the relative path of a folder inside the working tree: it does not begin with `/` or `~`, has no part `..` or `.git`, and is not the top of the working tree.
3. git lists no untracked file in that folder of the main folder, files it ignores included. A tracked hook can read such a file, and then every commit in the clone would fail.
4. In the clone git tracks a file in that folder, and no part of the path is a symbolic link.

It SHALL set the value after the submodules are checked out, and SHALL run none of the carried hooks itself. It SHALL copy no file of a git directory. A clone that is used again SHALL keep the setting it has, also none.

`create` SHALL print one line on stderr that begins `hooks:` (closed list): `hooks: carried`, with the value and the hooks, and with the hooks of the main folder that are not in the clone when there are any; `hooks: none` when the main folder runs no hook; `hooks: same` when a new clone runs the hooks of the main folder without a setting of its own; `hooks: not run in the clone`, with the hooks, where the main folder runs them from, and the reason; or `hooks: kept` when a clone that is used again runs the hooks of the main folder. The line SHALL hold no control character of a value or a file name.

`scripts/idd-clone.py hooks --cwd <dir>` SHALL print one line on stdout when the main folder that the working tree of `<dir>` was made from (a clone of `create`, a folder of rest mode, a linked worktree) runs a hook that does not run in `<dir>`, naming those hooks and where the main folder runs them from, and one line when that cannot be told. Otherwise it SHALL print nothing. It SHALL exit `0` in each of these cases, because it is a notice and a person may have left the hooks out, and `2` on a usage error.

`/idd-all` SHALL run that command in Phase 5 before the push of a pull-request run, rest mode included, and before the close stage of a direct-commit run; `idd-implement` SHALL run it before its own push, and `/idd-all-chain` before the push of the cluster branch. A printed line SHALL go into the report word for word, and the run SHALL NOT then report that the checks before the push passed. The folder of a rest run has no hooks (capability `idd-all-rest`), and the line says so there.

The git commands of `idd-clone.py cleanup` SHALL run no hook of the clone.

#### Scenario: A push from the clone runs the hook of the main folder

- **GIVEN** a main folder with `core.hooksPath=.githooks` and a tracked `.githooks/pre-push` that is on origin
- **WHEN** `idd-clone.py create 7` made the clone, and a commit is pushed from it
- **THEN** `pre-push` ran, and the push failed when the hook failed

##### Example: what create does with the hooks of the main folder

| the main folder | `core.hooksPath` the clone gets | the line |
| --- | --- | --- |
| `.githooks`, tracked and on origin, with `pre-commit` and `pre-push` | `.githooks` | `hooks: carried …` with both; a commit and a push from the clone run them |
| the same, written `./.githooks/` | `./.githooks/` | `hooks: carried …` |
| `.githooks` that holds only a tracked README | `.githooks` | `hooks: carried … (no hook in it)` |
| `.githooks` with `pre-push` on origin and a `pre-commit` origin does not have | `.githooks` | `hooks: carried … (pre-push); not in the clone: pre-commit` |
| `.githooks` with `post-checkout`, and a submodule | `.githooks` | `hooks: carried …`; `create` ran no hook |
| an absolute path; `../hooks`; `~/hooks`; `.`; `.git/hooks` | none | `hooks: not run in the clone …`, not a folder inside the working tree |
| `.githooks`, not tracked | none | `hooks: not run in the clone …` with the file |
| `.husky`, tracked, whose hook reads the ignored `.husky/_/husky.sh` | none | `hooks: not run in the clone …` with that file; a commit and a push from the clone go through |
| `.githooks` is a symbolic link; `tools/hooks` with `tools` one | none | `hooks: not run in the clone …` with the link |
| `.githooks`, tracked only in a commit origin does not have | none | `hooks: not run in the clone …` |
| no value, `pre-push` in the git directory | none | `hooks: not run in the clone …` |
| a global `.githooks`, tracked and on origin | none of its own | `hooks: same …`; a push from the clone runs the hook |
| `pre-push` that a git template puts into both | none | `hooks: same …` |
| an absolute path, and a git template that puts another `pre-push` into the clone | none | `hooks: not run in the clone …` |
| only `pre-push.sample`; a folder named `pre-commit`; a file that is not executable; an empty value | none | `hooks: none …` |
| `.githooks`, and a clone of an earlier call whose value the person changed or removed | as the person left it | `hooks: not run in the clone …: the clone was there before …` |
| `.githooks`, and a clone of an earlier call that has it | unchanged | `hooks: kept …` |

#### Scenario: A folder that does not run the hooks is told before the push

- **GIVEN** a main folder whose `pre-push` is its quality gate, and a clone of it in which that hook does not run
- **WHEN** a run is about to push from the clone
- **THEN** one line names `pre-push` before the push, the push is made, and the report holds the line

##### Example: what hooks says about a folder

| `--cwd` | stdout | exit |
| --- | --- | --- |
| a clone with the setting; the main folder; a linked worktree | empty | 0 |
| a clone without the setting, or a folder below its top | `hooks: not run here …` with `pre-push` and `core.hooksPath=.githooks` | 0 |
| a clone with the setting, or a linked worktree, on a branch without the folder | the same line | 0 |
| a clone in which two hooks do not run | one line with both | 0 |
| a folder of a rest run | the same line | 0 |
| a clone with the hook of a git template that the main folder has too | empty | 0 |
| a clone whose main folder is not there | `hooks: it cannot be told …` | 0 |
| outside every repository | empty | 0 |
| no `--cwd`, no value, or something more | empty | 2 |

#### Scenario: Cleanup runs no hook of the clone

- **GIVEN** the clone of issue 7 with the hooks of the main folder, clean, with everything on origin
- **WHEN** `idd-clone.py cleanup 7` runs from the main folder
- **THEN** the clone is removed, and none of its hooks ran

##### Example: cleanup of a clone with hooks

| a hook in the carried folder | `cleanup 7` | the hook |
| --- | --- | --- |
| `reference-transaction`, which runs when a ref changes | exit 0, removed | did not run |
| `post-index-change`, which `git status` can run | exit 0, removed | did not run |
