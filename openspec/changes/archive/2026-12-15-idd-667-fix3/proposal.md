## Problem

Verify round 3 of #667 was interrupted; the three reviewers that had answered found that the scan of the places that start a process still lets through forms that reach os or subprocess by another way (an attribute of a module of lib/, an import of the name from such a module, sys.modules, the dictionary of os, globals()), that its getattr rule accepts a list that grows and a name a lambda rebinds, and that its test cases pass when any rule fires, not the rule the case is about. The header of the scan, the Example and the CHANGELOG said the scan allows "nothing else".

## Root Cause

The scan looked only at the bare names os and subprocess, and its texts claimed completeness that a reading of source cannot give.

## Proposed Solution

- The scan works from closed lists: the modules that may be imported; os, subprocess and sys only as name.attribute, with a closed list of the attributes of sys; no attribute named as a module and no dunder attribute outside a short list, on any value; no use of the built-in names that reach a namespace; getattr in two forms only.
- Each test case names the reason the scan must give.
- The Example lists the forms that are reported, and the requirement says what the scan does not cover.

## Non-Goals

- No change to rest-queue.py, close-stage.py or lib/.
- The scan does not try to follow what ctypes or a module outside lib/ does.

## Success Criteria

- The scan reports nothing on the helpers as they are, and reports each of the 24 forms of the test for the reason that names it.
- rest-queue, close-stage and spec-change pass.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/spawn_scan.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
