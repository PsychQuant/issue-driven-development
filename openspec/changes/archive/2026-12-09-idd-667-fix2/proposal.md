## Problem

Verify round 2 of #667 left three checks that do not hold what their Examples state, and one requirement sentence that is wrong. The scan of the places that start a process is a list of forbidden forms, so the forms the Example names itself (os or subprocess under another name, pty, a star import) pass it, and a git_env defined in another module passes too. The check of the URL of the existing-work repository compares with the origin the starting repository has now, not with the URL the run stored. The check that delete-branch removed the section of the branch cannot tell an empty section header, or a config that cannot be read, from a removed section. The requirement "The close stage gives no process GIT_CONFIG" says every process goes through one function; there are two.

## Root Cause

The scan was written as the list of forms the reviewer of round 1 named, not as the list of forms that are allowed. The two other checks compare with a value that is equal in the fixture whether or not the code does what the Example states.

## Proposed Solution

- The scan becomes scripts/tests/rest-queue/spawn_scan.py and reports whatever is not on a closed list of allowed forms; the Example states that list by its outcome and adds a row of twelve forms the scan reports in a copy of the helpers.
- The Example "GIT_CONFIG does not move the writes of the helpers" sets origin of the starting repository to another URL after start, so the stored URL and the current one differ.
- The Example "delete-branch under GIT_CONFIG" states that the config of the clone can be read and has no key and no section header of the branch.
- The requirement "The close stage gives no process GIT_CONFIG" names both functions.

## Non-Goals

- No change to rest-queue.py, close-stage.py or lib/: the reviewers found no place that starts a process with GIT_CONFIG.
- A process started through ctypes, or by a module outside lib/, is not covered by the scan; its header says so.

## Success Criteria

- The scan reports nothing on the helpers as they are, and reports each of the twelve forms in a copy.
- A next that reads the origin of the starting repository again fails the URL check; a delete-branch that leaves an empty section header fails its check.
- rest-queue, close-stage and spec-change pass.

## Impact

- Affected specs: idd-all-rest, idd-pr-hitl-modes
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/rest-queue/spawn_scan.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
