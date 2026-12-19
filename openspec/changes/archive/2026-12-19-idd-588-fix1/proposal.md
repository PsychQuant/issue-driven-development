**GitHub-side tracker**: #588

## Why

change `idd-588-ci-gate-preflight` 新增的兩條 requirement（「status answers without running anything」「idd-all checks the gate's configuration before it implements」）把各種情況寫成條文裡的表格，沒有寫成 Example，`spec-change.py links` 因此把它們列為沒有可執行檢查。測試已經有（`idd-ci-gate` 與 `ci-preflight` suite）。

## What Changes

- 兩條 requirement 各加一個 Example：「results of status」與「what ci-preflight.sh prints and exits with」，內容是既有測試檢查的情況。行為不變。
- 兩個 suite 的 `spec-example:` 標記改指向 Example 的標題。

## Non-Goals

- 改閘門或 `idd-all` 的行為。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 兩條 requirement 補上 Example。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/ci-preflight/test.sh`
