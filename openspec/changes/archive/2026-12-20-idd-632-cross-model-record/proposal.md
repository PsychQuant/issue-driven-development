**GitHub-side tracker**: #632

## Why

跨模型那一席沒有交出審查時，gate 只認報告裡的固定字串。報告換個說法、或整輪沒有派那一席而寫 5 / 5，就會被讀成完整的一輪並自動合併。

## What Changes

- `verify-round.py codex-seat` 代替 `codex-call` 執行，記下呼叫怎麼結束；貼報告前由程式寫成 `Round check:` 行。
- `verify-gate.py` 讀那一行；`close-stage.py` 只在它寫 `completed` 時合併，沒有那一行也不合併。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 新增一條 requirement。
- `idd-pr-hitl-modes`: 新增一條 requirement。

## Impact

- Affected specs: `idd-verify`, `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/scripts/verify-gate.py`
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
