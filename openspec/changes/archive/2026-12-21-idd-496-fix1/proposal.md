**GitHub-side tracker**: #496

## Why

#496 第 3 項，協調者在 PR #853 的修正輪決定（可以撤回，記給維護者）：一張 issue 開著兩個以上 `idd-<N>-` change 時，`open-change` 停下並列出它們，不再取 active 的那一個。

## What Changes

- `open-change` 回 `error`（結束碼 2），原因列出每一個 change；契約第 3 步與 `idd-plan` 因此印 `stop:`。原本取 active 的那個測試一起改。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/skills/idd-plan/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh`, `plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh`
