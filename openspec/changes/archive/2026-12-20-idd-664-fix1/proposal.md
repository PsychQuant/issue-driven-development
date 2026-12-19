**GitHub-side tracker**: #664

## Why

被移除的是唯一的 capability 時，`specs/` 底下沒有被追蹤的檔案，`links` 回 `error`，合法的移除到不了 PR。

## What Changes

- `archive-settle` 刪掉最後一份主規格之後留一個 `.gitkeep`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
