**GitHub-side tracker**: #634

## Why

探測停下的清理沒有先確認 run-state 是不是已經被另一個 `/idd-all` 換掉。

## What Changes

- `close-stage.py reset --run-id` 只刪這次 run 自己的紀錄，別的 run 的留著並以 4 結束。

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
