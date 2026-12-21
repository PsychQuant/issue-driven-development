**GitHub-side tracker**: #510

## Why

PR #853 的審查（三個 Codex 席位）在這個 change 的程式上找到的缺陷，這一輪修正。續跑時要改 plan 留言的清單，`plan` 卻只給標題，沒有留言 id；同名的留言有兩則時只能再自己挑。

## What Changes

- `plan` 印 `comment_id`（它讀的那一則的 id），`idd-implement` 用它改留言。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh`
