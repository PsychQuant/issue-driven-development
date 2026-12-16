## Problem

Verify round 1 of #674 found one gap and three small defects. The watcher of the suites gives `rest-queue.py start` its own GIT_CONFIG late, because start now refuses one it finds; no test checks that it does, so a watcher that stopped doing it would report every process of start as clean. With GIT_DIR and GIT_CONFIG both set, start names only the first. The text of what the watcher does not see leaves out start, and names one process where it is every environment copied before the first one.

## Root Cause

The late setting was added without a test of its own, and the two kinds of variable are checked one after the other.

## Proposed Solution

A fake helper named start, run without GIT_CONFIG in the caller, passes a copy of its environment to two processes: the first is reported OK, the second BAD. start collects every variable that is set and names them in one answer. The header of the watcher, the requirement and the skill say what they leave out.

## Non-Goals

- A run that names its issue still inherits GIT_CONFIG; the CHANGELOG now says so.

## Success Criteria

- The rest-queue suite fails when the watcher no longer sets GIT_CONFIG for start, and when it sets it before start looks.
- start with GIT_DIR and GIT_CONFIG set exits 3 and names both.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/spawn-audit/sitecustomize.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
