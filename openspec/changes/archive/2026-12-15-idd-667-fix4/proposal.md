## Problem

The check that no process of the helpers gets GIT_CONFIG read the source of the helpers for the forms that start a process. Verify rounds 2, 3 and 4 of #667 each found forms it let through (round 4: more than ten), and its texts claimed more than it did. A reading of Python source cannot list every way to reach a module or rebind a name.

Round 4 also found that two tests of "the section is gone" read the wrong file: the path git printed was relative to the clone and was opened from the directory the suite ran in.

## Root Cause

The property is about what a started process is given; the check looked at how the code is written.

## Proposed Solution

- Remove the scan of the source (scripts/tests/rest-queue/spawn_scan.py). The rest-queue and close-stage suites watch the two helpers with an audit hook while they run them: a process started with no environment of its own, with an environment that has GIT_CONFIG, or by a call that takes no environment fails the suite.
- The watcher has its own test: a script named as a helper that starts processes in the forbidden ways.
- The two section checks read the config file by its absolute path, accept the spellings of the header git accepts, and check that the command succeeded.

## Non-Goals

- No change to rest-queue.py, close-stage.py or lib/.
- A path of the helpers no scenario runs, and a process started through ctypes, are not covered; the requirement says so.

## Success Criteria

- With child_env changed to return the whole environment, the suites fail on the watcher's check.
- rest-queue, rest-queue-sweep, close-stage and spec-change pass.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/spawn-audit/sitecustomize.py
  - Removed: plugins/issue-driven-dev/scripts/tests/rest-queue/spawn_scan.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/run_parallel.py
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
