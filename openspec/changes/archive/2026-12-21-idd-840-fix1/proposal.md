**GitHub-side tracker**: #840

## Why

`idd-840-comment-author-rule` 讓 `idd-implement` 的 plan 查詢帶 `--authors writers-or-operator`，但既有的 requirement「idd-implement posts no plan of its own when an approved plan exists」仍寫 `approved_plan` 只看 `OWNER`、`MEMBER`、`COLLABORATOR` 貼的 plan，兩條互相矛盾。

## What Changes

- 那條 requirement 改成「算數的最新一則 plan」，並寫明 `idd-implement` 的呼叫把執行流程的帳號也算進去；Example 加一列。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/tests/comment-author-rule/test.sh`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`
