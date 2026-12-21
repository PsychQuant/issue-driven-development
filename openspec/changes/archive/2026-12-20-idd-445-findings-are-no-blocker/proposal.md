**GitHub-side tracker**: #445

## Why

verify 沒過時 `idd-update` 把 findings 寫進 `### Blocking`，actionability gate 把它讀成外部阻擋，下一輪修正開不了。

## What Changes

- verify 沒通過的 findings 寫進 `### Open verify findings`；`### Blocking` 只放程式之外的原因。讀取端不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `actionability-gate`: 見 spec delta。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-update/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
