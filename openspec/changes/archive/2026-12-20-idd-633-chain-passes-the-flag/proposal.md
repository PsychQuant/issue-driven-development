**GitHub-side tracker**: #633

## Why

`idd-all-chain` 沒有轉傳 `--accept-no-cross-model`，也沒有寫明額度用完時 chain 怎麼辦。

## What Changes

- chain 接受並轉傳旗標，在建 cluster branch 之前探測一次並問一次。
- 寫明沒有那一席的 issue 怎麼算，以及 sub-run 仍因探測停下時怎麼處理。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-chain`: 見 spec delta。

## Impact

- Affected specs: `idd-all-chain`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
