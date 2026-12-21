**GitHub-side tracker**: #633

## Why

verify 第 1 輪：chain 的每個 sub-run 仍會再做一次啟動探測。

## What Changes

- `--in-chain` 的 sub-run 不跑啟動探測；每一輪 verify 派出前的探測照舊。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-chain`: 見 spec delta。

## Impact

- Affected specs: `idd-all-chain`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
