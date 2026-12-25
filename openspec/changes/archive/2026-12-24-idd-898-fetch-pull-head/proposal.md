**GitHub-side tracker**: #898

## Problem

`idd-close` Step 1.55 用已合併 PR 的 head commit 檢查 branch 的內容有沒有落地。squash 合併後 branch 被刪掉的 PR，那個 commit 只在做過 branch 的 clone 裡；在別的 clone 結案時只印「could not verify」，沒有檢查。

## Root Cause

- Step 1.55 只 fetch 預設 branch，`check-merge-completeness.sh` 只讀本機已有的 object。

## Proposed Solution

- 本機沒有那個 commit 時，先從 `origin` 取 `refs/pull/<PR 號>/head`，再檢查；不建 branch、不帶 tag。
- 取不到時照舊印「could not verify」，結案繼續。

## Non-Goals

- `check-merge-completeness.sh` 的判定不變，它自己仍不碰網路。
- issue 的 repo 不是 `origin` 時，不去 issue 的 repo 取它的 PR。

## Success Criteria

- 在新的 clone 結案時，沒有落地的 commit 會被報出來。

## Impact

- Affected specs: `idd-close-merge-completeness`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/scripts/check-merge-completeness.sh, plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh, plugins/issue-driven-dev/CHANGELOG.md
