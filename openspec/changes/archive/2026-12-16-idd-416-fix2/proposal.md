## Why

`idd-416-fix1` recorded which commits were withheld after a security finding and compared histories. An amended or rebased branch no longer matched, its idea of a clean verify was not the close stage's, and a second marker for resumed branches was needed.

## What Changes

- The record is per branch. While it is there, every push of the branch is refused, whatever its history.
- `close-stage.py gate` answers `settled`, the condition the close stage itself merges on, and `keep-commits.sh` uses that answer.
- The marker for resumed branches is gone: a stop before verify pushes unless the branch is withheld.

## Non-Goals

- Guarding against a person or an agent that removes the record on purpose.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`: what clears a withheld branch.

## Impact

- Affected specs: cloud-session-runtime
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/keep-commits.sh
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
