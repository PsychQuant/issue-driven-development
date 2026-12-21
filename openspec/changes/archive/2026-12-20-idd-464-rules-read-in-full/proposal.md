**GitHub-side tracker**: #464

## Why

規則只讀第一頁，而且只在等 CI 之前讀一次。

## What Changes

- 讀完每一頁，讀不完就停。
- 推送之前最後再讀一次規則與保護。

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
