**GitHub-side tracker**: #880

## Problem

在 git 的 linked worktree 裡啟動的 `/idd-all` 停在 Step 0.5 的 spec preflight，訊息沒有寫怎麼接著做。`idd-clone.py create` 可以建需要的 clone，但位置固定在主資料夾裡，只能動自己 worktree 的代理用不了。手動建的 clone 沒有本機設定檔，CI 閘門回「not configured」。

## Root Cause

- `spec-preflight-early.sh` 只轉述 `spec-change.py preflight` 的一句話。
- clone 的位置寫死在 `create`、`cleanup`、`list`、`workdirs.py` 與 `close-stage.py handover`。

## Proposed Solution

- 停在 `linked-worktree` 時，印出可以直接執行的 `create` 指令、clone 的位置與換位置的寫法、用 `--cwd` 重跑的寫法。
- `create` 加 `--dir <位置>`。位置記在各 worktree 共用的 git 目錄，建立、清理、列出、接手都照它找。
- 位置只收兩種：所有 git repository 之外，或這個 repo 的 linked worktree 裡的 `.claude/worktrees/clone-<N>`。
- `idd-worktree.sh cleanup` 與 `idd-clone.py cleanup` 直接看磁碟：資料夾裡有另一個可能有自己東西的 git repository 就留著。`idd-close` 先清 clone 再清 worktree。

## Non-Goals

- 不自動建 clone。預設的位置在主資料夾裡，而 run 看不出自己是不是被規定不准動它。
- 不改 `spec-change.py preflight` 的訊息，也不改 `idd-implement`、`idd-plan` 單獨執行時的停法。
- 不放寬 `cleanup` 的六項條件；資料夾裡另有 git repository 時留著，是新加的一項。

## Success Criteria

- 印出的指令照抄就能建 clone，clone 的 `local.json` 與主資料夾相同，以 `--cwd` 重跑通過 spec preflight。
- 帶 `--dir` 建在 worktree 裡的 clone，兩邊的 `git status` 都看不到它；從主資料夾執行的 `cleanup` 清得掉它。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `concurrent-session-tree-lock`, `idd-worktree-isolation`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/spec-preflight-early.sh, plugins/issue-driven-dev/scripts/idd-clone.py, plugins/issue-driven-dev/scripts/idd-worktree.sh, plugins/issue-driven-dev/scripts/idd-workdirs.py, plugins/issue-driven-dev/scripts/lib/workdirs.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/references/worktree-isolation.md, plugins/issue-driven-dev/references/working-tree-writers.md, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/CHANGELOG.md
