**GitHub-side tracker**: #657

## Why

PR #853 的審查（三個 Codex 席位）在這個 change 的程式上找到的缺陷，這一輪修正。只改名、沒有換內文的 requirement 仍保有它的 Example，`delta-check` 卻把它排除在重複標題的計算外。

## What Changes

- 只有內文被 delta 取代或移除時，才不計主規格那條 requirement 的 Example；只改名的照算。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
