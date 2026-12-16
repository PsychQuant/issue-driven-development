## Why

The review of the pull request of #416 found that a cloud run could still lose its verified commits (a new container has no local CI command, so the run ended without a push), that the mention gate let a login after a CJK letter pass in a UTF-8 locale, that a body file could change between the scan and the send, and that the host of a repository was dropped. It also found smaller gaps in the blocks that depend on shell state.

## What Changes

- One step, `scripts/keep-commits.sh`, pushes the branch of a cloud run that ends before Phase 5, without a pull request; not when a security finding stopped the run. In a cloud session a missing local CI command counts as remote mode.
- `gh-egress.sh` scans and sends one private copy of a body file, gives the same answer in every locale, runs its Python isolated, names the host to `gh`, follows a renamed repository once, reads lists as CSV, and checks the arguments of `edit-comment`.
- `gh-rest.sh issue-view` refuses a pull request; `--allow-pr` reads one. It names the host, and reads the comments of several issues side by side.
- The blocks of `idd-all` and Step 5.5 of `idd-implement` stop when the path, the branch or the answer about `--pr-by-caller` is missing.
- `check-existing-work.sh` answers `resume` for a branch with work that is only in the clone.

## Non-Goals

- `pr-list --state closed` stays as it is: it includes merged pull requests because `gh pr list --state closed` does.
- A change of what a run does outside a cloud session when it stops early.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`: the writes, the reads, the early stops and the lost state.
- `idd-existing-work-lookup`: a branch that is only in the clone.
- `idd-pr-hitl-modes`: how `idd-implement` is told that its caller opens the pull request.

## Impact

- Affected specs: cloud-session-runtime, idd-existing-work-lookup, idd-pr-hitl-modes
- Affected code:
  - New: plugins/issue-driven-dev/scripts/keep-commits.sh
  - New: plugins/issue-driven-dev/scripts/lib/egress_body.py
  - Modified: plugins/issue-driven-dev/scripts/gh-egress.sh
  - Modified: plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py
  - Modified: plugins/issue-driven-dev/scripts/lib/gh_rest.py
  - Modified: plugins/issue-driven-dev/scripts/lib/mention_scan_text.py
  - Modified: plugins/issue-driven-dev/scripts/check-existing-work.sh
  - Modified: plugins/issue-driven-dev/scripts/check-closed-without-summary.sh
  - Modified: plugins/issue-driven-dev/scripts/idd-worktree.sh
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - Modified: plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - Modified: plugins/issue-driven-dev/references/claude-code-remote-tools.md
