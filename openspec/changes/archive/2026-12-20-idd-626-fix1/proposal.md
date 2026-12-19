**GitHub-side tracker**: #626

## Why

`idd-verify` 的規格還寫著只有舊制留言與 `third-party clone` 不受規格審查；skill 已經也放過 `declined`（#626），並把留言交給 `links`（#660）。

## What Changes

- `idd-verify` 的 requirement 補上 `declined` 與 `links --file`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 修改 requirement。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
