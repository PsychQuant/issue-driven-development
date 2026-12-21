**GitHub-side tracker**: #357

## Why

Review of PR #855: the spec said a tracker is never diagnosed, but a direct `/idd-diagnose #<Epic>` did not ask `tracker-check.py`. And `/idd-all-chain` Phase 0.4 asked whether a tracker root had a Diagnosis, with "run /idd-diagnose first" as the default, which can never succeed for a tracker.

## What Changes

- `idd-diagnose` Step 0.4 asks `tracker-check.py check` before its Clarity gate and stops for a tracker.
- `idd-all-chain` Phase 0.4 leaves tracker roots out of the readiness question.
- `references/milestone-first-tracking.md` and `references/north-star-tracker.md` list both.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `north-star-tracker`: one requirement.

## Impact

- Affected specs: `north-star-tracker`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/milestone-first-tracking.md`
  - Modified: `plugins/issue-driven-dev/references/north-star-tracker.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
