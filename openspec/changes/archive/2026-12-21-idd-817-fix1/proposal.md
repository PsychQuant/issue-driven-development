**GitHub-side tracker**: #817

## Why

The review of PR #860 found that the helper read the verify reports of the first five pull requests an issue points at and said nothing of the others, so a failing report on the sixth gave `nothing after`; and it listed ten commits and then a count, while the spec says each gets a line.

## What Changes

- `ic-stale.py` names the pull requests the issue points at after the first five as not read, and lists every commit on a line of its own (it listed ten and then a count).

## Non-Goals

- Nothing else of the requirement changes.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-final-state`: requirement "idd-close points out a checklist that was written before a later fix round", see delta.

## Impact

- `scripts/ic-stale.py` 的 `reports_after`、`run`, and its suite.
