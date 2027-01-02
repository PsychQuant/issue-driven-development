## MODIFIED Requirements

### Requirement: Stale-lock reclaim by holder liveness

A session attempting to acquire a lock that is already present SHALL decide whether to reclaim it by judging whether the **holder is still alive**, never by judging whether the holder is **done**. When the recorded PID is valid, the decision SHALL follow this table, which is closed: there are only these six rows, and no other case may be inferred from them.

| Recorded PID | Start time in the lock (`start=` or `pid_start=`) | Start time read now from the same source | Holder |
| --- | --- | --- | --- |
| not a running process (`kill -0` fails) | any | not read | stale |
| running | none (old-format lock) | the process started more than one hour after the lock's `epoch`, and its age is not read as 0 | stale (the PID was reused) |
| running | none (old-format lock) | any other time, or the time or the `epoch` cannot be read | live |
| running | present | the source gives nothing | live |
| running | present | equal after whitespace normalization | live |
| running | present | different | stale (the PID was reused) |

For a lock without a start time the age of the process SHALL be read with `ps -o etime=`; the hour is there because the wall clock may have been set forward since the lock was written. An unknown start time SHALL NOT count as a different one. A value SHALL be compared only with a value of the same source, `start=proc:…` with `/proc` and `pid_start=` with `ps`; when the source of the recorded value gives nothing now, the start time is unknown, whatever the other source says. A stale lock SHALL be reclaimed atomically and acquisition SHALL succeed; a live holder SHALL make acquisition report held-by-live-other. `reclaim-stale` SHALL follow the same table. A heartbeat-TTL check MAY serve only as a backup when the PID cannot be verified; a lock SHALL NOT be reclaimed merely because the holder appears idle.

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

##### Example: a lock without a start time and a running PID

| The process runs for (`ps -o etime=`) | The lock was written | `acquire` returns |
| --- | --- | --- |
| `05:00` | two weeks ago | 0 (reclaimed) |
| `3-00:00:00` | two weeks ago | 0 (reclaimed) |
| `20-01:02:03` | two weeks ago | 3 |
| `05:00` | 50 minutes ago | 3 |
| cannot be read | two weeks ago | 3 |
| `05:00` | no `epoch` in the lock | 3 |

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

### Requirement: The place of a standalone clone can be given

`scripts/idd-clone.py create <N> --repo-root <dir> --dir <place>` SHALL make the clone of issue `<N>` at the path `<place>`, so that a session that may write only in its own worktree can have one. `<place>` is the clone itself, not the folder above it; the folders above it SHALL be made when they are not there, and when no clone is made the empty ones it made SHALL be removed again. The helper SHALL write no file in the working tree of the main folder then. In the git directory the worktrees share it SHALL write the exclude rules it writes anyway, the record of the place, `idd-clone-places`, and an empty lock file, `idd-clone-lock`. The helper SHALL use and print the real path.

Two kinds of place SHALL be taken (a closed list), besides the usual one:

1. a path outside every git repository;
2. `.claude/worktrees/clone-<N>` of a linked worktree of this repository, when git ignores it there and the worktree is not inside a clone `create` made.

It SHALL refuse with exit `4`, and make no clone, in exactly these cases:

1. The place is of neither kind, or it cannot be told whether it is in a git repository.
2. Something is at the place that is not the clone of issue `<N>` made for this main folder. A clone made for another checkout of the same origin is not, and nothing SHALL be written into it; the clone this main folder recorded is its own also when the main folder was moved since.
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
| none, or the recorded place | recorded and there, and the main folder was moved since (or this is a copy of it, and the original is away) | 0 | the recorded place; its mark names the main folder where it is now |
| where it was moved to by hand | recorded, and moved, the main folder too | 0 | the new place, recorded |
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
