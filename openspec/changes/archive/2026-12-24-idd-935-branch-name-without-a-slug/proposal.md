**GitHub-side tracker**: #935

## Problem

標題沒有英文字母或數字的 issue，branch 名稱是 `idd/<N>-`。rest mode 的 `close-stage.py push` 不接受這個名稱，所以 implement 與 verify 都做完之後推不出去。

## Root Cause

- slug 只留 `a-z0-9`，全中文的標題得到空字串，前面的 `-` 照樣接上。這個做法在 idd-all、idd-all-chain、idd-implement 與 pr-flow 各寫了一次。
- 名稱合不合只在最後的 `push` 檢查，記下名稱的 `init` 不檢查。

## Proposed Solution

- `scripts/lib/branchname.py` 是產生名稱與判斷名稱的唯一一處，slug 是空的時候給 `idd/<N>`；標題讀不到時停下，不建 branch。
- rest mode 的 `close-stage.py init` 用 `push` 的同一個判斷，在診斷之前就停。
- 舊版的 `idd/<N>-` 仍然算這張 issue 的 branch，進行中的 run 接著做、推得出去。
- 標題沒有 slug 時接著哪一條，idd-all 與 idd-implement 都問 `branchname.py pick`：先問 origin，看 `idd/<N>-` 與 `idd/<N>` 誰有自己的 commit；兩條都有就停下。
- `idd-close` Step 1.55 檢查這張 issue 的每一條本機 branch，不只第一條。
- `idd-worktree.sh create` 的 `--slug` 給了而是空白時以 2 停下。
- 只認 `idd/<N>-*` 的五個地方也認 `idd/<N>`。
- slug 是空的時候，Spectra change 的名稱是 `idd-<N>-change`。

## Non-Goals

- 不把中文標題音譯或翻譯成 slug。
- 不改名既有的 branch 或 change。

## Success Criteria

- 標題是「修正匯出時的錯誤」時，idd-all、idd-implement 建出 `idd/19`，idd-all-chain 建出 `idd/chain-28`。
- rest run 在 `idd/5` 與舊的 `idd/5-` 上都能 `init`、`push`、開 PR；`idd/5-修正` 在 `init` 就以 64 停下。

## Impact

- Affected specs: `idd-pr-hitl-modes`、`idd-all-rest`、`idd-all-chain`、`idd-close-merge-completeness`、`idd-worktree-isolation`、`spec-on-every-issue`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/branchname.py
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/idd-worktree.sh, plugins/issue-driven-dev/scripts/take-branch.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/references/pr-flow.md, plugins/issue-driven-dev/references/chain-flow.md, plugins/issue-driven-dev/references/batch-and-cluster.md, plugins/issue-driven-dev/references/worktree-isolation.md, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/scripts/tests/branch-slug/test.sh, plugins/issue-driven-dev/scripts/tests/take-branch/test.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh, plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh, plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh, plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv, plugins/issue-driven-dev/CHANGELOG.md
