**GitHub-side tracker**: #817

## Why

`scripts/ic-stale.py` read the local commits after the newest Implementation Complete with the pattern of #816 (`issueprs.grep_pattern`), which also took the issue repository's `OWNER/REPO#N`. Since #348 and #368 the default branch has one bounded rule for "this commit names issue N", `scripts/lib/issuerefs.py`, and a caller does not carry a pattern of its own.

## What Changes

- The local history of `ic-stale.py` is read with `issuerefs.git_ere`, the pattern of the commit lookup of `idd-close` Step 1.6.
- A commit that names the issue only with a repository in front, the issue's own included, is not listed.

## Non-Goals

- The commits of the issue's merged pull requests are read from GitHub as before.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-final-state`: requirement "idd-close points out a checklist that was written before a later fix round", see delta.

## Impact

- `scripts/ic-stale.py`, the `ic-stale` suite.
