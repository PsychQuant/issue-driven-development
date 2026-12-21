**GitHub-side tracker**: #348

## Why

Skills found "the commits that reference issue N" with `git log --grep="#$NUMBER"`, a substring match: `#10` found `#107`, `#100`, `x#100` and `owner/repo#10`. A Current Status listed another issue's commit, the input auto-detect of `idd-verify` took other issues' commits into the diff range, and the semantic gate of `idd-close` was satisfied by another issue's commit. The rule that excludes those forms already existed for PR bodies (`references/pr-issue-matching.md`, `scripts/lib/issuerefs.py`); commit messages did not use it.

## What Changes

- `scripts/lib/issuerefs.py` gains `git_ere`: the same two guards as a POSIX extended expression (git has no look-behind). `scripts/issue-ref.py N` prints it, and refuses anything that is not an issue number with exit 2 and nothing on stdout; `--then TEXT` puts a literal after the number.
- Every commit lookup on an issue number runs `git log -E --grep="$REF_RE"` with that pattern and stops when it cannot be built: `idd-update` Step 3, `idd-close` Step 1 and Step 1.6 (and `scripts/close-final-state.py`, which now reads its pattern with `-E`), `idd-issue` Step 4.8, `idd-verify` Step 0.5, `idd-all-chain`, `idd-report`, `idd-reorganize`.
- `idd-verify`'s check that a PR refs the issue compares whole lines (`grep -qx`).
- `scripts/marketplace-members.py` keeps its substring lookup on purpose (more commits only add touched plugins); its text and `references/distribution-detection.md` say so.

## Non-Goals

- The routing lookup of `idd-close` Step 4.5 (`ROUTE_RE`), which already has a boundary of its own and also accepts the repository-qualified form.
- The PR-body matching of `references/pr-issue-matching.md` itself.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`: the module has one more importer, and a new requirement for commit lookups.

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/issue-ref.py`
  - New: `plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/lib/issuerefs.py`
  - Modified: `plugins/issue-driven-dev/scripts/close-final-state.py`
  - Modified: `plugins/issue-driven-dev/scripts/marketplace-members.py` (text only)
  - Modified: `plugins/issue-driven-dev/skills/idd-update/SKILL.md`, `idd-close/SKILL.md`, `idd-issue/SKILL.md`, `idd-verify/SKILL.md`, `idd-all-chain/SKILL.md`, `idd-report/SKILL.md`, `idd-reorganize/SKILL.md`, `idd-comment/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/pr-issue-matching.md`, `distribution-detection.md`, `usecase-routing.md`, `batch-and-cluster.md`, `external-agent-delegation.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
