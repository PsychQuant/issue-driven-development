**GitHub-side tracker**: #827

## Why

The review of PR #860 found that two gate runs on one clone at the same time could leave the temporary submodule entries behind. A second run that started after the first one's submodule step took the first run's entries for the clone's own; the first run removed them at its end, and the second run, ending last, wrote them back.

## What Changes

- The gate reads the clone's `submodule.*` entries again right after its submodule step, and at the end puts back only what that step changed, and only while those keys still have the values the step gave them.
- A key that is gone after the step is never written back: the step adds and sets, it removes nothing.

## Non-Goals

- No lock: two runs keep running at the same time. A run whose `git submodule update` reads an entry another run is removing fails its step and is error.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: requirement "The submodule step leaves the clone's git config as it found it", see delta.

## Impact

- `scripts/idd-ci-gate.sh`, the `ci-gate-stopped` suite.
