**GitHub-side tracker**: #541

## Why

change `idd-541-ci-gate-pgid-and-signal-record` 新增的「The gate names its check's process group」沒有 Example，`spec-change.py links` 因此把它列為沒有可執行檢查的 requirement。測試已經有（`idd-ci-gate` 與 `ci-gate-stopped` suite），只是 spec 沒有可以對上的 Example，測試裡的標記寫的是 requirement 的名稱。

## What Changes

- 這條 requirement 加一個 Example「where the process group id is printed」，內容就是既有測試檢查的三種情況。行為不變。
- 兩個 suite 的 `spec-example:` 標記改指向 Example 的標題；`idd-ci-gate` suite 另外標出「the exit-code line」那個 Example 的檢查。

## Non-Goals

- 改閘門的行為。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 一條 requirement 補上 Example。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/ci-gate-stopped/test.sh`
