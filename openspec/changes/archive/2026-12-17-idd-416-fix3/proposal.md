## Why

Two more reviews of the pull request of #416 found that a remote behind an ssh alias was not resolved and another remote was used, that `edit` changed pull requests, that a redirect could lose a `create` or `comment`, that GitHub drops assignees without a word, and that old tracking refs could make a cloud run say that nothing had to be kept.

## What Changes

- The wrapper reads what it is about to change before the first write, and takes the repository name from there.
- The remote `gh` would take, or a refusal; never another remote.
- A warning names the assignees that GitHub left out.
- `keep-commits.sh` asks origin.
- A cloud run without the `spectra` command says at Step 0 where it will stop.

## Non-Goals

- A change of the spec stage's contract (#742).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`: the writes, keeping commits, the warning about Spectra.

## Impact

- Affected specs: cloud-session-runtime
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py
  - Modified: plugins/issue-driven-dev/scripts/lib/gh_rest.py
  - Modified: plugins/issue-driven-dev/scripts/lib/gh-rest.sh
  - Modified: plugins/issue-driven-dev/scripts/keep-commits.sh
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
