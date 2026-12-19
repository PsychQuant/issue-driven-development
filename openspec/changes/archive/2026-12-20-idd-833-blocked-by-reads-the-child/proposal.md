**GitHub-side tracker**: #833

## Why

`idd-issue` 的 `--blocked-by` handler 用建立當時的正文整份寫回，會蓋掉之後的編輯。

## What Changes

- 在同一次呼叫裡重讀 child 的正文，只在前面接上標註；讀不到就略過這一層並回報，run 不停。

## Non-Goals

(none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/blocked-by-handler/test.sh`
