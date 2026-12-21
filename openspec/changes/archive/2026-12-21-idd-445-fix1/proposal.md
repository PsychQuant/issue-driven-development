**GitHub-side tracker**: #445

## Why

verify 第 1 輪：模板說 phase 一離開 needs-fix 就拿掉 `### Open verify findings`，比要求早。

## What Changes

- 那一節留到之後有一輪 verify 通過為止。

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
