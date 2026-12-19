Tests live in `plugins/issue-driven-dev/scripts/tests/idd-tree-lock/test.sh` (`assert-helpers.sh`, `git-fixture-helpers.sh`). A `ps` shim on PATH drives each row of the decision table; the holder pid is a real `sleep` process. Each Example check carries a `spec-example: concurrent-session-tree-lock / <title>` line.

## 1. Tests first

- [x] 1.1 Fixtures 15-22 for the five-row table, whitespace normalization, `reclaim-stale`, the `pid_start` written by both writers, and a round trip with the real `ps`; verify: 8 checks fail before the helper changes

## 2. Helper

- [x] 2.1 [after: 1.1] `scripts/idd-tree-lock.sh`: `pid_start` and `lock_info` (one content definition for both writers), the closed table in `holder_is_live`; verify: idd-tree-lock passes under bash 5 and `/bin/bash` 3.2

## 3. Documentation

- [x] 3.1 [after: 2.1] `references/worktree-isolation.md` lock contract and liveness bullet; `CHANGELOG.md` `## [Unreleased]`; verify: git-fixture-isolation, skill-positional-params, skill-arg-parsing pass
