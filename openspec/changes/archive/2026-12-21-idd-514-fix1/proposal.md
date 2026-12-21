**GitHub-side tracker**: #514

## Why

verify 第 1 輪：Codex 那一席看得到完整呼叫鏈時，沒有被要求寫出來。

## What Changes

- Codex 那一席也要寫出 diff 看得到的呼叫鏈，看不完整時才標明讀碼推得。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 見 spec delta。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/reviewrules.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
