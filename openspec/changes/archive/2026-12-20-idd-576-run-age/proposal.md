**GitHub-side tracker**: #576

## Why

run-state 的 24 小時從建立時間算。一次 run 跑了多輪 verify、又停下來等人，自己就會超過；收尾被擋，重跑要再花一整輪 verify。有停止模式的 run 早已從最後一輪算起。

## What Changes

- 每一種 run 的期限都從紀錄裡最後一輪 verify 算起。
- 沒有停止模式的 run 另外不超過建立後 7 天。

## Non-Goals

- (none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。
- `local-ci-gate`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
