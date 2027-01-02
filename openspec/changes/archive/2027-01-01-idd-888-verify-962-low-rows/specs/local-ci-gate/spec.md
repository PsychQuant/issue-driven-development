## MODIFIED Requirements

### Requirement: Exit codes report the result

The gate SHALL exit 0 only when the command exits 0. It SHALL exit 1 when the command exits non-zero, and 2 when the command exceeds `ci.timeout_seconds` (default 3600), after terminating its process group. The gate SHALL NOT wait without a limit for a command it cannot stop (the system refuses the signal, or the signal has no effect): the gate waits at most ten more seconds for it in all, exits 2 as for any other timeout, and says on stderr which process group was not stopped and may still be running. The same limit and message hold for its submodule step, which stays exit 4, and for a command that is running when the gate itself is stopped. When the close stage runs the gate and stops because of it, its reason SHALL name that process group too. A command that was stopped, or that ended by itself, SHALL NOT get that message. The message is about the process the gate started: once that one has ended, the gate does not look for another process of its group that the signals did not end, and `idd-all` Phase 4.5 SHALL name this among the cases in which something of a check is left. Invalid configuration SHALL exit 4 and SHALL NOT count as passing.

##### Example: results

| Command | timeout_seconds | Exit | RESULT |
| ------- | --------------- | ---- | ------- |
| `true` | unset | 0 | pass |
| `false` | unset | 1 | fail |
| `sleep 5` | 1 | 2 | timeout |
| `true` | `abc` | 4 | error |

#### Scenario: Timed-out command leaves no children

- **WHEN** the command starts a background child and exceeds the timeout
- **THEN** the gate exits 2 and the child is no longer running

#### Scenario: The check cannot be stopped when its time is up

- **GIVEN** a command that exceeds `ci.timeout_seconds`
- **WHEN** the signal that ends its process group fails or has no effect
- **THEN** the gate exits 2 within that time and the ten seconds, although the command goes on, and stderr names the process group

##### Example: the reason of a stop names what may still be running

| The gate | its stderr | The reason of the close stage ends with |
| --- | --- | --- |
| exits 2 | `process group 4711 was not stopped` | `process group 4711 was not stopped and may still be running` |
| exits 2, run with `--mode local` in the place of remote checks that never started | `process group 4712 was not stopped` | `process group 4712 was not stopped and may still be running` |
| exits 2 | nothing of the kind | the command that shows the result |

##### Example: a check that cannot be stopped

| When the time is up | Exit | stderr has `process group <id> was not stopped` |
| ------------------- | ---- | ----------------------------------------------- |
| the system answers that the signal is not permitted, and the command goes on | 2 | yes, with the id of the `PGID=` line |
| the system answers that the signal was sent, and the command goes on | 2 | yes, with the id of the `PGID=` line |
| the command ends on the signal | 2 | no |
| (not reached: the command exits 0 in time, and signals are not permitted) | 0 | no |


<!-- @trace
source: idd-local-ci-gate
updated: 2026-11-02
code:
  - CLAUDE.md
-->
