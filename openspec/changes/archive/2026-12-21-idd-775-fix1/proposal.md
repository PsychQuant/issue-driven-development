**GitHub-side tracker**: #775

## Why

Review of PR #855: `/idd-issue last` looks for the duplicate in the target repository, but its follow-up comment was sent with `/idd-comment #N` alone. With `--target` nothing is written back, so `/idd-comment` could take the repository of the current directory and post on the same number there.

## What Changes

- `references/issue-last.md` Step 7 sends the follow-up with `/idd-comment #<N> --repo "$GITHUB_REPO"`, the repository `find` searched.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-issue-last`: one requirement.

## Impact

- Affected specs: `idd-issue-last`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/issue-last.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/issue-last/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
