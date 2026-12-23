**GitHub-side tracker**: #866

## Why

PR #869 的審查：`no-repo-change.py` 只認得 `-`、`*`、`+` 開頭的 checklist 項目，沒勾的編號項目（`1. [ ]`）會被忽略，沒做完的 issue 被當成做完。

## What Changes

- 編號項目與引用區塊裡的項目也算。

## Non-Goals

- `idd-close` Step 0 自己的 checklist 規則不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-routing-outcome`

## Impact

- Affected specs: `idd-close-routing-outcome`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/no-repo-change.py`, `plugins/issue-driven-dev/scripts/tests/no-repo-change/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
