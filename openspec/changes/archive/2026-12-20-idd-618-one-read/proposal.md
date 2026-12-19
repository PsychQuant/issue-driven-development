**GitHub-side tracker**: #618

## Why

`next` 與 gate 比對 run id 之後又重讀一次紀錄，中間被換掉時會拿別的 run 的紀錄做決定。

## What Changes

- 比對與決定用同一次讀到的紀錄。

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
