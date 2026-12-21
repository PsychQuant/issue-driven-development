**GitHub-side tracker**: #824

## Why

verify 第 1 輪：宣告的版本只要開頭是 x.y.z（例如 0.7.0-rc.1）就被當成達標。

## What Changes

- 版本必須恰好是 x.y.z，否則是 version-unknown。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `superpowers-integration`: 見 spec delta。

## Impact

- Affected specs: `superpowers-integration`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/plugin-dirs.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
