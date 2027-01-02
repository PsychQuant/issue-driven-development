**GitHub-side tracker**: #893

## Problem

reviewer 為了查證會自己跑指令，但提示詞沒有位置寫這個 repo 的哪些指令不能跑。一席在複本裡跑了會碰到真實資料的測試；另一席印出整份行程清單，別的程式放在啟動參數的 token 因此進了對話與紀錄檔。

## Root Cause

`verify-round.py rules` 寫給每一席的規則沒有這一項，設定檔也沒有欄位可以寫。

## Proposed Solution

- 固定的一條，每個 repo、每個 profile 都有：不列出整份行程清單、行程參數或環境變數。
- 設定檔欄位 `verify_forbidden`：字串的陣列，逐項寫進五席的規則，放在兩個標記之間。讀不懂就停下，不派 reviewer。
- 只認使用者自己、沒有被 git 追蹤的設定檔，條件與 `ci.command` 相同；受審的 commit 不能寫進規則，也不能拿掉清單。
- 放在規則檔裡，兩個 backend 的提示詞都會帶到。

## Non-Goals

- 不準備一份跑不到那些測試的複本。做法每個專案不同，issue 的這一點仍開著。
- 不攔截 reviewer 實際下的指令。

## Success Criteria

- 五席的規則都有固定的一條，以及設定列出的每一項，逐字相同。
- 設定讀不懂，或欄位寫在不算數的檔裡時，沒有規則檔，結束碼是 2。
- linked worktree 用 main worktree 的設定檔；找不到時印一行說明。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/verify-profiles.md, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/CHANGELOG.md
