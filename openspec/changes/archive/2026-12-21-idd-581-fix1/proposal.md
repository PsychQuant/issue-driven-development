**GitHub-side tracker**: #581

## Why

Review of PR #855: `pr-ref-index.py` took "the merged PRs were not read" from the verdict `unknown` only. An open PR (E1) settles the verdict at `blocked` without the merged list, so a listing whose issues all had open PRs printed no warning although no merged PR was read.

## What Changes

- `pr-ref-index.py` reads the helper's `errors`: when they name the merged PR list, every open issue without a merged declaring PR is listed as unknown, whatever its verdict.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`: one requirement.

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/pr-ref-index.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-list-merged-work/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
