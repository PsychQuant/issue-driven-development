**GitHub-side tracker**: #907

## Problem

前一張 issue 的 PR 已經驗證完、但暫時不能合併時，依賴它的下一張沒有寫明的做法。執行的人要不停下來等，要不自己想出怎麼疊分支、之後怎麼 rebase。

## Root Cause

- `/idd-all` 的分支一律從預設 branch 開，verify 的範圍與「每個 commit 都引用這張 issue」的檢查也以預設 branch 為準。文件只說明為什麼這樣，沒有說遇到依賴時怎麼辦。

## Proposed Solution

採 issue 的第一個做法，只寫文件：

- `references/pr-flow.md` 加一節：從前一張的分支開始並記下那個 commit，做到 implement 為止；前一張合併之後 `git rebase --onto`，確認只剩這一張的 commit，再從 verify 繼續。
- 寫明 rebase 之前不可以 verify、push、開 PR，也不可以跑 `/idd-all #N`；雲端 session 不能這樣做。
- `/idd-all` 說明為什麼從預設 branch 起跳的地方指到那一節。

## Non-Goals

- `/idd-all` 不疊分支：不加指定 base 的選項，run-state 不記 base，也沒有 script 代做 rebase。

## Success Criteria

- 照那一節的指令順序做，前一張 squash-merge 之後，下一張的範圍只剩自己的 commit 與檔案；前一張在合併前又多了 commit 時也一樣。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/stacked-branch/test.sh
  - Modified: plugins/issue-driven-dev/references/pr-flow.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md
