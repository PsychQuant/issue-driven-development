**GitHub-side tracker**: #832

## Why

The review of PR #860 found that `idd-all` Phase 5 printed `reusing <PR> (body refreshed)` right after `gh-egress.sh pr-edit` failed: the block printed a warning, then the success line, and ended with 0. The open pull request kept the text of an earlier round while the run said it was refreshed and went on towards the merge. Since #832 the wrapper can refuse the text, so the case is no longer rare.

## What Changes

- Phase 5 says `body refreshed` only when `pr-edit` succeeded. When it fails, the block stops the run with exit 1 and says that the open pull request keeps its earlier text, and whether the wrapper refused the text or `gh` failed.

## Non-Goals

- Opening a pull request is unchanged: a failure there already stopped the block.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`: requirement "The title and the body of a pull request go through the wrapper", see delta.

## Impact

- `skills/idd-all/SKILL.md` Phase 5, the `cloud-session` suite.
