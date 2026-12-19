**GitHub-side tracker**: #472

## Why

Workflow 拒絕從 plugin cache 載入引擎，所以照 skill 寫的跑，Tier 1 每次都失敗，要靠執行者臨場想辦法。

## What Changes

- `verify-round.py engine-copy` 把引擎複製到 session 工作目錄裡 git 忽略的位置，跑完刪掉。
- 複製不了或 Workflow 拒絕時，算 Tier 1 不可用的一種，走 manual fan-out。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 新增一條 requirement。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/working-tree-writers.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
