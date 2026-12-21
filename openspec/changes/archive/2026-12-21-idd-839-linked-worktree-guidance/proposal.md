**GitHub-side tracker**: #839

## Why

#480 之後，spec preflight 在 git 的 linked worktree 裡回 `linked-worktree` 並停下（repo 留規格、帳號有寫入權時）。#488 把 `idd-implement` Step 0.4 的自動隔離改成獨立 clone，但幾份文件仍叫人或代理用 `idd-worktree.sh create` 開 linked worktree 來跑 issue，照做會停在 preflight。

## What Changes

- `references/worktree-isolation.md` 新增一節，列出 linked worktree 還適用的三種工作（封閉列舉），並在 v1 的說明前與 Case B 的流程前指向它。
- `references/pr-flow.md` 的 concurrent-session isolation、`references/parallel-orchestration.md`、`references/cross-repo-cwd.md` 的範例、`idd-implement` Step 0.5 的兩段說明，改成指向 `idd-clone.py create`。
- 規格 `parallel-orchestration` 的兩句改寫；`idd-worktree-isolation` 加一條 requirement。
- `idd-worktree.sh` 與它的測試不動。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-worktree-isolation`
- `parallel-orchestration`

## Impact

- Affected specs: `idd-worktree-isolation`, `parallel-orchestration`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/tests/linked-worktree-guidance/test.sh`
  - Modified: `plugins/issue-driven-dev/references/worktree-isolation.md`, `plugins/issue-driven-dev/references/pr-flow.md`, `plugins/issue-driven-dev/references/parallel-orchestration.md`, `plugins/issue-driven-dev/references/cross-repo-cwd.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`
