**GitHub-side tracker**: #496

## Why

以 `## Implementation Completeness review` 開頭的較新留言會被 `ic` 選中，`declared` 讀成 legacy，封存檢查因此放行。verify 否決 `no behaviour change` 之後建第一個 change 的路徑沒有要求先貼 plan 行，中斷後重跑停在第 3 步，無人值守時過不去。

## What Changes

- `ic` 的標題後面不得直接接 ASCII 英數字、底線或連字號。
- 第 7 步：第一個 change 也先貼 plan 行再 propose；`idd-all` 的說明相同。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-change-answers/test.sh`
