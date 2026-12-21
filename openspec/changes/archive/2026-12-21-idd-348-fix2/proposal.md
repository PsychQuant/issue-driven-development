**GitHub-side tracker**: #348

## Why

Review of PR #855: with no input, `idd-verify` Step 0.5 turned the number of commits that reference the issue into `HEAD~N..HEAD`. With the bounded match, a branch whose last commit belongs to another issue gave N = 1 and the review took that other commit, not the issue's.

## What Changes

- `scripts/issue-ref.py --range --base REF N` prints `HEAD~K..HEAD` only when that range holds exactly the K commits that reference `#N`; nothing when none does; exit 3 when they are not the last commits.
- `idd-verify` Step 0.5 and the example of `references/usecase-routing.md` use it, and stop and ask for the input on exit 3.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`: one requirement.

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/issue-ref.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/usecase-routing.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
