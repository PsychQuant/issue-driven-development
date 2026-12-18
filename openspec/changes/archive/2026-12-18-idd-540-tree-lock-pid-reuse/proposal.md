**GitHub-side tracker**: #540

## Why

`scripts/idd-tree-lock.sh` judged a lock holder alive with `kill -0 <pid>` alone. After the holder's session ended, the operating system can give the same pid to an unrelated process; `kill -0` then succeeds and `acquire` returns 3 (held by a live other) for a lock nobody holds. `idd-implement` Step 0.4 then escalates into a linked worktree, and an issue that needs a spec change stops at the Step 0.6 preflight (`linked-worktree`). Nothing tells the user that the lock is stale.

## What Changes

- The lock file records one more line, `pid_start=`, the start time of the recorded pid as `ps -o lstart=` prints it with `LC_ALL=C` and `TZ=UTC0`, whitespace collapsed. Both writers (first acquire and the re-entrant refresh) write it; when `ps` cannot read it the value is empty.
- With a valid pid, `holder_is_live` follows a closed five-row table: pid dead → stale; pid alive and the lock has no or an empty `pid_start` → live; pid alive and `ps` fails or prints nothing now → live; pid alive and the start times are equal → live; pid alive and the start times differ → stale (pid reused). An unknown start time never counts as different (fail closed).
- `acquire` and `reclaim-stale` both use that table, so a lock whose pid was reused is reclaimed.
- Old-format locks (no `pid_start` line) keep the previous behaviour. Readers that look up `holder=`, `pid=`, `heartbeat=` or `epoch=` by line prefix are unaffected by the extra line.

## Non-Goals

- #396 (acquire and `.gitignore`, release leaving the lock file) is a separate issue.
- Reading `/proc/<pid>/stat` on Linux instead of `ps`: not done here (see the open question in the issue's implementation comment).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `concurrent-session-tree-lock`: the lock records the holder's start time; a live pid with a different start time is a stale lock.

## Impact

- `plugins/issue-driven-dev/scripts/idd-tree-lock.sh`
- `plugins/issue-driven-dev/scripts/tests/idd-tree-lock/test.sh`
- `plugins/issue-driven-dev/references/worktree-isolation.md`
- `plugins/issue-driven-dev/CHANGELOG.md`
