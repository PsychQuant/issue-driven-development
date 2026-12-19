**GitHub-side tracker**: #754

## Why

`spec-change.py links` 只認得 `spec-example:`。Spectra 自己的 `spectra-apply` 要測試帶的是 `spectra-scenario: <capability> / <Scenario>[ / <Example>]`，照它寫的 repo 每一輪 verify 都多出一批不成立的 Blocking 列。

## What Changes

- 有 Example 的 requirement：每個 Example 由 `spec-example:` 或三段的 `spectra-scenario:`（最後一段是 Example 標題）擇一對上。
- 沒有 Example、也沒有 `No executable check:` 理由的 requirement：它的任一個 Scenario 有兩段的 `spectra-scenario:` 標記就算有檢查。
- 兩種標記都找不到才回報缺漏。

## Non-Goals

- 不檢查 `spectra-scenario:` 中間那一段的 Scenario 標題：Example 標題在 capability 裡本來就唯一。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改、新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
