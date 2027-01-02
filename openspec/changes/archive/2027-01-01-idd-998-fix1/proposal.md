**GitHub-side tracker**: #998

## Problem

PR 999 的審查找到：`marketplace-pins.py` 對 `sha` 只比對那個 commit 的版本號。版本號要到下次發版才會改，所以發布之後的任何 commit，甚至還沒合併的 PR 的 commit，都會得到 `ok`，而那正是 #998 要擋的內容。另外，同名的 branch 與 tag 並存時，Claude Code 裝的是 branch，檢查仍答 `ok`；`sha` 寫成 tag 本身的 id 時也答 `ok`，而 Claude Code 拒絕安裝。

## Root Cause

- 把「版本號相同」當成「就是發布的那一份」。同一個版本號涵蓋發布之後到下次發版之前的所有 commit。
- 只確認 tag 存在，沒有確認 Claude Code 用這個名字會取到什麼。

## Proposed Solution

- 有發布 tag 的版本只能寫 `ref`。沒有 tag 的版本，`sha` 是設定這個版本號的那個 commit。
- tag 或 commit 要在預設 branch 的歷史裡。
- 同名的 branch 存在時答 `wrong`。
- 讀不到 repository、沒有 git 時答 `unknown`，不中斷其他項目。
- README 寫明推送被拒之後先刪掉本機的 tag。

## Non-Goals

- 不檢查設定版本號的 commit 是不是真的發布過：沒有 tag 的版本沒有別的紀錄可以比對。下次發版起都有 tag。

## Success Criteria

- 7.1.0 寫成 `sha`、0.2.1 寫成設定它之後的 commit、或未合併的 commit，都得到 `wrong`。
- 現在的 `marketplace.json` 兩項都是 `ok`。

## Impact

- Affected specs: `plugin-release-source`
- Affected code:
  - Modified: scripts/marketplace-pins.py, plugins/issue-driven-dev/scripts/tests/marketplace-pins/test.sh, README.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md
