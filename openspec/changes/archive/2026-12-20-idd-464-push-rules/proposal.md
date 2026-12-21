**GitHub-side tracker**: #464

## Why

direct-commit 直接推預設 branch。token 是 admin 時，GitHub 讓它越過要求 PR 或 check 的規則，而且沒有人知道。

## What Changes

- 推送前讀預設 branch 的 ruleset 與 branch protection；有 direct push 會越過的規則就停在 verified，讀不到也停。
- 測試用的環境變數留在原處，docstring 寫明接受的理由。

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
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
