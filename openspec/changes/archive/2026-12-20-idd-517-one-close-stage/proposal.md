**GitHub-side tracker**: #517

## Why

兩個 close stage 同時跑時看不到彼此的 CI 失敗；人核准的重跑因等待逾時停下後，說可以再跑、實際卻被擋。

## What Changes

- 同一張 issue 一次只跑一個 close stage。
- 落地前重讀失敗紀錄。
- 核准記在 run-state，到下一次失敗才用掉。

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
