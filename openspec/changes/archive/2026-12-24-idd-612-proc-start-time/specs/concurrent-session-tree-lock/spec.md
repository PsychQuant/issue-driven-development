## MODIFIED Requirements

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
