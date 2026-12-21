**GitHub-side tracker**: #348

## Why

`idd-348-bounded-commit-lookup` exempted `scripts/marketplace-members.py` on the ground that more commits can only add touched plugins. That is half of it: when the issue has no commit of its own, a commit of another issue whose number starts the same (`#310` for `#31`) also makes condition 4 hold, and the narrowing can turn a sync offer into a silent skip. The documentation on main had recorded that very case as a limitation that #348 would remove. Its suite does not depend on the substring match.

## What Changes

- `scripts/marketplace-members.py` imports `scripts/lib/issuerefs.py` and runs `git log -E --grep` with `git_ere`; an issue number that is not 1 to 9 digits without a leading zero narrows nothing.
- `idd-close`, `references/distribution-detection.md` and `references/pr-issue-matching.md` say the lookup is the bounded one; the exception is gone.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`: the two requirements `idd-348-bounded-commit-lookup` touched.

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/marketplace-members.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/distribution-detection.md`, `pr-issue-matching.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh`, `marketplace-members/test.sh` (a comment)
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
