**GitHub-side tracker**: #634

## Why

verify 第 1 輪：檢查擁有者與刪除之間、刪除之後再清 marker 之間，另一個 run 接手時會被清掉。

## What Changes

- 擁有者在鎖內再查一次；探測停下的清理用 `reset --run-id … --finish yes` 一次刪掉紀錄與 marker。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 spec delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
