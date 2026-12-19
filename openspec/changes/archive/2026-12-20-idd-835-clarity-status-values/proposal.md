**GitHub-side tracker**: #835

## Why

#322 讓診斷閘門把 Status 不在五個值之內的 Clarity 列算成未解決，close stage 的意圖檢查還是舊的讀法：同一列會擋住診斷，卻不擋 merge。

## What Changes

- 五個值與讀法移到 `scripts/lib/clarity.py`，兩處共用。
- close stage 對 Clarity Surface 標題下的表套用同一條規則；其他標題下的表照舊。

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
  - Modified: `plugins/issue-driven-dev/scripts/lib/clarity.py`, `plugins/issue-driven-dev/scripts/lib/intent.py`, `plugins/issue-driven-dev/scripts/clarity-gate.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
