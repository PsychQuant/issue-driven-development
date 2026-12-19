**GitHub-side tracker**: #517

## Why

run 停在 CI 那一道而 commit 沒變時，Phase 6 已刪掉 run-state，只剩兩條不合適的路：人在 CI 紅燈時自己 merge，或再花一整輪 verify。

## What Changes

- `reset --keep-stopped yes`：Phase 6 替停下而沒有 merge 的 run 留下紀錄與結果。
- `run --retry yes`：這個 commit 沒過 CI 之後，只在人要求時再檢查一次；每次失敗記進 run-state。
- 結果帶 `rerun`、`ci_attempt`、`ci_earlier_failures`，closing summary 列出每一次。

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
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/references/close-stage-rerun.md`
