**GitHub-side tracker**: #897

## Problem

分支開著的時候預設 branch 發布了新版，再併入時分支的 CHANGELOG 條目會沒有衝突地落在已發布的版本底下。`catch-up.sh` 每一輪 verify 之前都做這種合併，卻沒有任何一步會發現。

## Root Cause

- 發布把 `[Unreleased]` 改成版本標題，並在上面放一個新的空的 `[Unreleased]`；分支加的是下面的一行。兩邊改的行不同，git 沒有衝突可報。
- 合併之後只重跑 CI 閘門，測試看不到條目在哪個標題底下。

## Proposed Solution

- `catch-up.sh` 合併成功之後，對兩邊都有的每一個 `CHANGELOG.md`，看分支比併進來的 commit 多出來的行屬於哪一個 `## ` 標題。那個標題是版本號、而且併進來的 commit 上已經有，就多印一行，寫出檔名、行號與版本。
- `/idd-all` Phase 4 看到這一行時，先把條目移回 `[Unreleased]` 並 commit，再跑 CI 閘門與 verify。

## Non-Goals

- script 不自己移動條目：有人會刻意替舊版本補紀錄。
- 不檢查手動做的合併，也不檢查 `catch-up.sh` 回 `current` 的情況。

## Success Criteria

- 發布落進來時印出那一行，合併的結果與結束碼不變。
- 沒有發布、分支沒有動 CHANGELOG、只改已發布段落的錯字、分支自己就是發布、或沒有 `CHANGELOG.md` 時，輸出與以前相同。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/catch-up.sh, plugins/issue-driven-dev/scripts/tests/catch-up/test.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md
