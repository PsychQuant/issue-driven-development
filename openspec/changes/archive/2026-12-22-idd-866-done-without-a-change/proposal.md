**GitHub-side tracker**: #866

## Why

做完但 repo 內沒有改動的 issue（例如清理本機的 worktree）查不到 commit 與 PR，`idd-close` Step 4.5 把它記成 `abandoned`，Step 6.5 還問要不要發布。

## What Changes

- Implementation Complete 有固定的一行 `**Repository change**: none`。
- 新增 `scripts/no-repo-change.py`：那一行存在、checklist 全部勾完、查不到 commit 與 PR 時才回 `none`。
- `none` 時 Step 4.5 不寫 outcome，Step 6.5 不問，audit 寫 `no change in the repository (skipped)`。
- spec 契約寫明這種 issue 宣告 `no behaviour change`，屬於 (d)。

## Non-Goals

- 不新增第五種宣告，也不新增 routing outcome 的值（`idd-route` 只收 `merged` 與 `abandoned`）。
- 沒有那一行時兩步照舊。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-routing-outcome`
- `distribution-detection`
- `spec-on-every-issue`

## Impact

- Affected specs: `idd-close-routing-outcome`, `distribution-detection`, `spec-on-every-issue`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/no-repo-change.py`, `plugins/issue-driven-dev/scripts/tests/no-repo-change/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/references/agent-routing.md`, `plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh`, `plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
