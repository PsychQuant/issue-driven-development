**GitHub-side tracker**: #554

## Why

規格的標記在 submodule 裡時，在另外的 clone 或 worktree 跑 verify，`links` 會因為 submodule 沒有取出而回 `error`，報告多一列 Blocking，而 skill 沒有說怎麼處理。

## What Changes

- `idd-verify` Step 3 寫明怎麼辦：信任這條 branch 時取出 submodule 再重做規格對照；外部的 PR 不自動取出，照樣寫 Blocking 並寫明原因。
- worktree 那一半 #461 已經做了（`idd-worktree.sh create` 會初始化 submodule）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 新增一條 requirement。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
