**GitHub-side tracker**: #806

## Why

`--bundle-mode` 建 epic 前用 `gh label list --search` 查 `epic` label，Step 3.6 走本機路徑時用 `gh repo view` 查預設 branch，兩者都是 GraphQL。雲端 session 擋 GraphQL，這兩步在那裡回 HTTP 403。`--search` 又是最多 30 筆的模糊搜尋，存在的 label 可能不在結果裡。

## What Changes

- epic 的 label 改用 `scripts/issue-labels.py exists` 查。沒查成與不存在分開說，兩者都不帶 label 建 epic。
- 預設 branch 改用 `gh api repos/<repo> --jq .default_branch`。

## Non-Goals

- `idd-issue` 其他的 `gh repo view`（fork 偵測、權限）：Step 0.5 已有雲端的改寫對照。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-issue-labels`: 新增一條 requirement。
- `idd-issue-baseline-tag`: 本機路徑的例子改成只查預設 branch 一次。

## Impact

- Affected specs: `idd-issue-labels`, `idd-issue-baseline-tag`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/bundle-epic-create/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/baseline-tag-target/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/baseline-tag-guard/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/baseline-tag-remote-head/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
