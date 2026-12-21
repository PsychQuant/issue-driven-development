**GitHub-side tracker**: #596

## Why

第 2 輪起的 reviewer 沒有前文，已經處理過的點換個說法再報一次，或在同一處往更窄的情況挖。

## What Changes

- `verify-round.py history` 從 GitHub 上的 verify 報告、修正輪計畫與 Decision 留言整理出 `settled.md`，交給六席。
- 已修的是待核對的主張；coordinator 自己判 Rejected 的、嚴重的 Follow-up 不算已定。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 見 spec delta。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/verifyhistory.py`
  - Modified: `plugins/issue-driven-dev/scripts/lib/reviewrules.py`
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/verify-round.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
