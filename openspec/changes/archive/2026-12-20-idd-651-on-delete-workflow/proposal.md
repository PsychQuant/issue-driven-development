**GitHub-side tracker**: #651

## Why

刪 branch 會啟動 `on: delete` 的 workflow。它若會發布，就觸發了要先問人的事。合併那條路有對應的檢查，刪除沒有。

## What Changes

- 預設 branch 上有 workflow 宣告 `on: delete`、或事件讀不出來時，`delete-branch` 保留遠端 branch 並寫明原因；本機那條照舊。

## Non-Goals

- (none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
