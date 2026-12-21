**GitHub-side tracker**: #652

## Why

rebase 的資料夾進不去時被當成沒有在 rebase。

## What Changes

- 只有確認檔案不存在才算沒有在 rebase。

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
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
