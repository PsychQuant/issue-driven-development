## Why

A Claude Code cloud session (web, mobile, scheduled) blocks GitHub GraphQL. Every `gh issue …`, `gh pr …`, `gh label list` and `gh repo view` call uses it and fails there with HTTP 403, while `gh api` REST works. `/idd-all` therefore stops at its first GitHub call. Since PR #426 tried this on an older main, `/idd-all` also learned to merge and close by itself (#392) and to run every open issue (#478); in a container that disappears, with Claude as the only verifier, neither should happen.

## What Changes

- `scripts/gh-egress.sh` keeps its gates and dispatches `create`, `comment` and `edit` through GitHub's REST API, locally and in the cloud alike. Unsupported flags are refused. The gates now read the arguments as the transport does, and a call takes one body.
- The scripts that read GitHub on the `/idd-all` path read through `scripts/lib/gh-rest.sh`, which returns the field names of `gh … --json`.
- In a cloud session `/idd-all` takes the PR path, behaves as if `--review` was given and stops at verified; `close-stage.py` records that and refuses to merge, push or close there. A run without an issue number and `--in-chain` are refused.
- `idd-all`'s bash blocks and the two GitHub reads of the spec wrapper use REST. `idd-all` opens the pull request itself after verify; `idd-implement` no longer opens one before it (`--pr-by-caller`).
- `idd-verify` runs Claude-only in a cloud session and says so. `idd-find`, `idd-ask`, `idd-report` and `idd-discuss` stop there with the reason.
- New reference `references/claude-code-remote-tools.md`: the mapping from porcelain to REST, what is unsupported, the setup script.

## Non-Goals

- Merging or closing from a cloud session, and rest mode there.
- Porting `idd-close`, `idd-comment`, `idd-edit`, `idd-config`, `idd-reorganize` and `idd-all-chain`.
- Rewriting the porcelain in the other skills: the agent maps it by the reference.
- Loosening the spec stage (#480) where the `spectra` command is missing: the run stops with the contract's message.
- A version bump.

## Capabilities

### New Capabilities

- `cloud-session-runtime`: how IDD detects a Claude Code cloud session, reaches GitHub there and where it stops.

### Modified Capabilities

- `idd-pr-hitl-modes`: the cloud rule of the mode resolution; who opens the pull request.

## Impact

- Affected specs: cloud-session-runtime (new), idd-pr-hitl-modes
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/cloud-session.sh
  - New: plugins/issue-driven-dev/scripts/lib/cloudsession.py
  - New: plugins/issue-driven-dev/scripts/lib/gh-rest.sh
  - New: plugins/issue-driven-dev/scripts/lib/gh_rest.py
  - New: plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py
  - New: plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - New: plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - New: plugins/issue-driven-dev/scripts/tests/gh-rest/test.sh
  - Modified: plugins/issue-driven-dev/scripts/gh-egress.sh
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py
  - Modified: plugins/issue-driven-dev/scripts/lib/ghread.py
  - Modified: plugins/issue-driven-dev/scripts/lib/discussions_api.py
  - Modified: plugins/issue-driven-dev/scripts/check-existing-work.sh
  - Modified: plugins/issue-driven-dev/scripts/check-diagnosis-readiness.sh
  - Modified: plugins/issue-driven-dev/scripts/check-closed-without-summary.sh
  - Modified: plugins/issue-driven-dev/scripts/process-attachments.sh
  - Modified: plugins/issue-driven-dev/scripts/idd-worktree.sh
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - Modified: plugins/issue-driven-dev/skills/idd-plan/SKILL.md
  - Modified: plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - Modified: plugins/issue-driven-dev/references/spec-wrapper.md
