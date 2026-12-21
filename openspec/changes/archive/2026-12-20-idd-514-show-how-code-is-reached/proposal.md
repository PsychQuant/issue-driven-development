**GitHub-side tracker**: #514

## Why

devil's advocate 沒有追呼叫路徑，就確認了另一個 reviewer「這段程式會跑到」的主張，換來一列要人處理的假陽性。

## What Changes

- 主張某段程式會跑到的 finding 要寫出呼叫鏈或實際跑過的指令；都沒有就寫明是讀碼推得。
- devil's advocate 確認別人的 finding 之前自己核對前提；coordinator 分類前先核對只靠讀碼的 MEDIUM 以上 finding。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 見 spec delta。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/reviewrules.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
