**GitHub-side tracker**: #629

## Why

verify 第 1 輪：啟動時探測到額度用完，之後那一席恢復了，run 仍可能自動合併。

## What Changes

- `close-stage.py init --codex-call` 自己探測，額度用完就寫進 run-state；close stage 與 `next` 讀它，這次 run 不自動合併。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 spec delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
  - Modified: `plugins/issue-driven-dev/scripts/lib/stopmode.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/verify-round.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
