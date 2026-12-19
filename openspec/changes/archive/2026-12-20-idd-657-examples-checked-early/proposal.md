**GitHub-side tracker**: #657

## Why

在 Example 底下寫 `No executable check:` 的 spec，propose、validate 與 apply 都不會擋，封存之後的連結檢查才回 `missing`，修正得另開一輪 fix change。

## What Changes

- `delta-check`（apply 之前與封存之前都跑）列出連結檢查不管有沒有測試都會退回的寫法：寫在 Example 底下的 `No executable check:`、同一個 capability 裡重複的 Example 標題、沒有標題的 Example。
- 「沒有 Example 也沒有那一行」不列：測試標 `spectra-scenario:` 也算，那時還不知道。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
