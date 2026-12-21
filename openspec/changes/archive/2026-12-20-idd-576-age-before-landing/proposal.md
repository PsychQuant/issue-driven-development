**GitHub-side tracker**: #576

## Why

期限只在 close stage 開始時查；等 CI 可以超過一小時，期限在中間過了也照樣合併。

## What Changes

- 合併或推送之前再查一次期限。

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
