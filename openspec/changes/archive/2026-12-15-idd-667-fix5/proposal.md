## Problem

Verify round 5 of #667 found no defect in the helpers. The watcher added in round 4 saw an inherited environment only in the five helper runs whose caller sets GIT_CONFIG: a new start that copies the caller's environment on any other path passed both suites. A failed write of the log was dropped, and the stated limits left out helper code run under another script name and the spawn way of multiprocessing. The fixtures of both suites wrote to the file an outer GIT_CONFIG names.

## Root Cause

The watcher looked for GIT_CONFIG without making sure the helper had one to pass on.

## Proposed Solution

- The watcher gives a helper whose caller has no GIT_CONFIG one of its own, a path that does not exist.
- A line that cannot be written stops the start; the suites fail when the log cannot be read.
- Both suites drop an outer GIT_CONFIG before they make a fixture.
- The section-header checks ignore letter case and know the older spelling; the watcher's own cases check that the process succeeded.
- The requirement and the header of the watcher state the limits.

## Non-Goals

- No change to rest-queue.py, close-stage.py or lib/.

## Success Criteria

- A start that copies the caller's environment, added to two commands of close-stage.py, fails the watcher's check in the close-stage suite.
- rest-queue, rest-queue-sweep, close-stage and spec-change pass.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/tests/spawn-audit/sitecustomize.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
