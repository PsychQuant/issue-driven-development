**GitHub-side tracker**: #676

## Why

verify 找到只有維護者能決定的事時，run 只會再修、再驗一輪，而那一輪照理仍判 Blocking：多花一整輪，結果不變。

## What Changes

- Findings 表的 Action 多一個值 `Needs decision`；報告算不乾淨，判定行要寫出筆數。
- `next` 遇到這種列就回 stop、不合併，有沒有停止模式都一樣，reason 寫明是哪幾列。
- Phase 4 停下之後照常開 PR；Phase 6 把這些列列進待辦。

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
  - Modified: `plugins/issue-driven-dev/scripts/verify-gate.py`, `plugins/issue-driven-dev/scripts/verify-round.py`, `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/scripts/lib/stopmode.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
