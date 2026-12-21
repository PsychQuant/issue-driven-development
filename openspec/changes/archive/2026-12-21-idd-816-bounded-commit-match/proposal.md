**GitHub-side tracker**: #816

## Why

#816 gave `marketplace-members.py scan` its own pattern for the local commits that cite the issue (`#N` behind `[A-Za-z0-9_./-]`, or the issue repository's `R#N`). Since #348 and #368 the default branch has one bounded rule for "this commit names issue N", `scripts/lib/issuerefs.py`, and says that a caller does not carry a pattern of its own; the commit lookup of `idd-close` Step 1.6 takes it through `scripts/issue-ref.py`. Two patterns for the same lookup answer differently for `R#N` and for a `.` in front of `#`.

## What Changes

- The local history of the scan is read with `issuerefs.git_ere`, the pattern of the commit lookup of Step 1.6.
- A commit that names the issue only as `R#N` does not cite it in the local history. Its pull request is still read from GitHub when it declares the issue.
- `issueprs.grep_pattern`, the pattern of #816, is removed; the bare reference of `issueprs.reference` is `issuerefs.precise`.

## Non-Goals

- The full form `R#N` in the body of a pull request of a separate code repository (#813) is not changed: it is not a commit message, and `issuerefs` has no such form.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `distribution-detection`: requirement "In a marketplace host only the plugins the issue touched are candidates", see delta.

## Impact

- `scripts/marketplace-members.py`, `scripts/lib/issueprs.py`, `references/distribution-detection.md`, `skills/idd-close/SKILL.md` (Step 6.5 text), the `marketplace-members` suite.
