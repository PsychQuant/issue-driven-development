## Problem

#753 的 verify 第 3 輪（PR #770）仍然沒有通過，擋住的六項都出在兩個地方：把比對結果寫成 decisions 的格式，以及同一份報告重套、退回之後的下一輪。

- 兩筆發現對到同一張舊 issue 時要各寫一筆 `new`，而 `new` 不接受重複的 issue 號。
- 重套同一份報告時靠標題認回原本的列，標題改過就認不到。
- 判斷第一個非空行時把縮排去掉，縮排四格的示範內容被當成對照表或舊留言。
- 退回做法留下不帶標記的留言之後，下一輪那張 issue 同時在 `legacy` 與一列沒有 issue 的列上，沒有規則說怎麼補回去。
- 整批略過與「沿用既有的列」、同一列又出現又被判定不成立，文字沒有說誰優先。

## Root Cause

decisions 的格式把三種不同的事都放進 `new`（全新的發現、對到舊 issue、重套時的同一筆），並用標題當成重套時的識別。標題可以改，issue 號可以重複，兩者都不是識別。

## Proposed Solution

- `new` 的每一筆帶 `key`（這一筆在報告裡的編號），列記下它；重套時用輪次與 `key` 認回原本的列。
- 對到舊 issue 寫在獨立的清單 `legacy`；`new` 只放還沒有列的發現，issue 號已經是某一列的就拒絕。
- 第一個非空行必須從行首開始。
- `filed` 可以用 `legacy` 列出的 issue 把一列補回來，那個號碼不另外匯成一列。
- Step 5b 寫明優先順序：先看 `legacy` 再進 checkpoint；整批略過只為沒有列的發現寫 `new`；同一列同一輪又出現又被判定不成立時以又出現為準；退回只處理全部比對之後剩下的。
- 列的 `issue`、`outcome`、`filed` 互相不一致的對照表、留言檔裡明寫的 `null`，回 `error`。

## Non-Goals

- #768、#771（含不在信任範圍的帳號貼出的對照表）、#766。
- 這一輪之後若 verify 仍有擋住的項目，不再修，回到設計討論。

## Success Criteria

`scripts/tests/followup-ledger/test.sh` 通過；`verify-external-writes`、`verify-scratch-paths`、`skill-description-contract` 通過；`spec-change.py links` 印 `ok`。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code: `plugins/issue-driven-dev/scripts/followup-ledger.py`、`plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`、`plugins/issue-driven-dev/skills/idd-verify/SKILL.md`、`plugins/issue-driven-dev/references/ic-r011-checkpoint.md`、`plugins/issue-driven-dev/CHANGELOG.md`
