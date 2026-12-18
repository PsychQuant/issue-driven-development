## MODIFIED Requirements

### Requirement: Shared-working-tree lock

The system SHALL provide a lock over a repository's shared working tree at `.claude/.idd/tree-lock`, acquired and released by a helper (`scripts/idd-tree-lock.sh`). Acquisition SHALL be atomic so that two simultaneous starts cannot both win. The lock SHALL record the holder's session id, PID, a heartbeat timestamp, and the start time of the recorded PID (`pid_start=`, as `ps -o lstart=` prints it with `LC_ALL=C` and `TZ=UTC0`, whitespace collapsed to single spaces and trimmed; empty when `ps` cannot read it). Both writers — the first acquire and the re-entrant refresh of a lock already held by the same id — SHALL write the same fields. Each field SHALL be its own `key=value` line, so that a reader that looks a field up by its line prefix is not affected by a field it does not know. The lock SHALL live under the gitignored `.claude/.idd/` namespace (tooling state), not under version control. Its local ignore rule SHALL be written through the canonical ignore-block writer to the common Git directory's `info/exclude`, never to tracked `.gitignore`. Existing host ignore rules, including exceptions for `local.json`, SHALL remain unchanged.

#### Scenario: two concurrent acquires yield exactly one winner

- **WHEN** two sessions call `acquire` on the same repository at the same time
- **THEN** exactly one acquire succeeds (the lock is held by that session) and the other reports the lock is held by a live other session

##### Example: acquire / held / release lifecycle

- **GIVEN** a repository with no tree lock
- **WHEN** session A calls `acquire`, then session B (a live process) calls `acquire`, then session A calls `release`, then session B calls `acquire`
- **THEN** A's first acquire returns 0 (acquired), B's first acquire returns 3 (held by live other), and after A releases, B's second acquire returns 0

#### Scenario: the lock records the holder's start time

- **WHEN** `acquire` writes the lock, first or as a re-entrant refresh
- **THEN** the lock holds a `pid_start=` line with the normalized start time of the recorded PID, or an empty value when `ps` fails

##### Example: what pid_start holds

| `ps -o lstart=` for the recorded PID | `pid_start=` written |
| --- | --- |
| `  Mon Jan  5 09:00:00 2026  ` | `Mon Jan 5 09:00:00 2026` |
| fails | empty |

---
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

The recorded PID SHALL be a **persistent process that represents the holder's live session** (the harness shell, `$PPID`) — NOT the ephemeral pid of the short-lived lock helper subprocess (`$$`), which dies the instant `acquire` returns and would make every subsequent acquire reclaim the lock unconditionally (defeating isolation entirely). Acceptance fixtures SHALL exercise alive/dead holders using a **separate process whose lifetime the test controls**, not the always-alive test-runner pid, so the fixtures fail if the recorded pid is the ephemeral helper pid.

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
