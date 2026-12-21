**GitHub-side tracker**: #816

## Why

The review of PR #860 found that with a declaring pull request read whole, a failed `git log` was taken as "no local commit", so the pull request's files alone could narrow the candidates (or print `untouched`) although the local commits may touch another plugin.

## What Changes

- `marketplace-members.py scan --github-repo`: when `git log` of the local history fails, a declaring pull request alone does not narrow the candidates, and the note says the local history could not be read.

## Non-Goals

- Nothing else of the requirement changes.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `distribution-detection`: requirement "In a marketplace host only the plugins the issue touched are candidates", see delta.

## Impact

- `scripts/marketplace-members.py` 的 `touched`, and its suite.
