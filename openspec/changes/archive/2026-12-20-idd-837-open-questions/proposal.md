**GitHub-side tracker**: #837

## Why

`/idd-issue --multi-finding` 依設計不跑 `/idd-clarify`。建立者手上有還沒回答的問題時，skill 沒說該怎麼記，有人把 Status 寫成 `open`。#322 之後 `/idd-diagnose` 會擋下這種值，但建立者要等到診斷被擋才知道寫錯。

## What Changes

- `idd-issue` Step 4.6 寫明：照 `/idd-clarify` 的格式寫區塊，Status 只寫 `surfaced`。

## Non-Goals

- 不在 multi-finding 結束時統一跑 `/idd-clarify`：跳過它是既有的設計，每張多一次互動。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-issue-multi-finding-source`: 新增一條 requirement。

## Impact

- Affected specs: `idd-issue-multi-finding-source`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/clarity-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
