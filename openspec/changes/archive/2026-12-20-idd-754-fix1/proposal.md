**GitHub-side tracker**: #754

## Why

三段標記只比對最後一段。Example 搬到別的 Scenario 底下之後，舊標記仍然算數。

## What Changes

- 三段標記的 Scenario 要是該 Example 所在的那一個。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
