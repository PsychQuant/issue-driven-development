## ADDED Requirements

### Requirement: A session recognizes its own lock whatever shell asks

`idd-implement` and `idd-close` SHALL name themselves to the lock helper with `--session-of "$PPID"`. The helper SHALL take the id from the first of these that is usable (closed list): `IDD_SESSION_ID`; `session-` followed by `CLAUDE_CODE_SESSION_ID`; `tree-` followed by the pid. It SHALL take the pid from `CLAUDE_PID` when that names a live process, and otherwise from the option's value when `ps` names that process `claude`, `node` or `bun`. Any other process may be a shell that ends with the command: the lock then SHALL record no pid, and its age decides whether it is stale, as for any lock whose pid cannot be verified. A caller with no such pid, no `IDD_SESSION_ID` and no `CLAUDE_CODE_SESSION_ID` SHALL take no lock: `acquire` returns 3 when a live session holds it and 4 otherwise, so that the caller is never stopped by its own earlier call.

With `--session-of`, a lock SHALL belong to the caller when its holder is the caller's id. When `IDD_SESSION_ID` is not set it SHALL also belong to the caller when it records the caller's pid and the caller's start time; a start time that is missing or cannot be read SHALL NOT count as equal. `acquire` SHALL return 0 for a lock that belongs to the caller, and `release` SHALL remove it. `--id` and `--pid` without `--session-of` SHALL behave as before.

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
