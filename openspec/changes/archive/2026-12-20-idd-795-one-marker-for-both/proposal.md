**GitHub-side tracker**: #795

## Why

IDD 的契約要求的標記 `spec-example:` 只有 IDD 自己的連結檢查讀得到，`spectra coverage` 只讀 `spectra-scenario:`，所以照契約做的 repo，`spectra-verify` 的覆蓋率一律是 0。連結檢查從 #754 起兩種都收。

## What Changes

- 契約、`idd-all` 的 propose args、`idd-implement` 改要求 `spectra-scenario: <capability> / <Scenario> / <Example>`。
- `spec-example:` 的舊測試照樣算數，不遷移。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh`
