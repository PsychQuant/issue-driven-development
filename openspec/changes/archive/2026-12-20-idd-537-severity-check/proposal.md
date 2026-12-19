**GitHub-side tracker**: #537

## Why

合併意見時嚴重度取最高，這條規則只寫在散文裡。報告由寫程式的同一個 orchestrator 填寫，把一項 MEDIUM 記成 LOW，gate 就判定乾淨並自動合併，沒有程式會發現。

## What Changes

- `verify-round.py sources` 列出 reviewer 交回來的 finding；`check` 逐項核對 MEDIUM 以上的每一項都有一列、嚴重度不低於它。
- 核對結果寫進報告的 `Round check:` 行；沒有核對過的報告不自動合併。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 新增一條 requirement。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/scripts/verify-gate.py`
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
