**GitHub-side tracker**: #421

## Why

Review of PR #855: in a linked worktree `git rev-parse --absolute-git-dir` names `.git/worktrees/<name>`, but git reads `info/exclude` from the common git dir, so the run log with a third party's words stayed visible to `git add -A`. Nothing checked that the exclusion took effect.

## What Changes

- `scripts/run-log-local.sh` writes the exclude git reads (`git rev-parse --git-path info/exclude`) and then asks `git check-ignore`; when the path is still not ignored it exits 3.
- The Stage 4.5 block stops on exit 3, before the run log is written.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-issue-multi-finding-source`: one requirement.

## Impact

- Affected specs: `idd-issue-multi-finding-source`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/run-log-local.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/multi-finding-third-party/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
