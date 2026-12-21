**GitHub-side tracker**: #654

## Why

帶 `--review` 或 `--in-chain` 的 run 只修 Blocking。沒有停止模式時，`next` 只看輪數：0 Blocking 的一輪也回 fix，與 Phase 4 的迴圈不一致，照字面做會多跑一輪 verify。

## What Changes

- `next`：這種 run 在 not_clean、0 Blocking 的一輪回 `stop`、`merge: false`，reason 寫明只修 Blocking。
- `to_fix` 對這種 run 只數 Blocking。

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
  - Modified: `plugins/issue-driven-dev/scripts/lib/stopmode.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
