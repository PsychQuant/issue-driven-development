**GitHub-side tracker**: #510

## Why

`idd-implement` propose 之後要把 tasks 寫進 plan 留言還是另貼一則，看最新那則 plan 的標題；那一則由模型自己讀留言挑，規格卻說有 Example 在檢查。維護者 2026-11-12 決定讓它可以檢查。

## What Changes

- `spec-change.py plan` 印 `heading`（它讀的那一則的第一行）；`idd-implement` Step 2 改用它。
- `idd-plan` 查詢的 Example 說每一列只印一行、只跑兩個 list 指令：測試改成逐列檢查。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh`, `plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh`
