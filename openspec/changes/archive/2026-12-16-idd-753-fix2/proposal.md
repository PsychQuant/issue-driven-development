## Problem

#753 的 verify 第 2 輪（PR #770）仍然沒有通過。第 1 輪的 13 項多數修好了，新找到的集中在三類：

- 沒開成的發現不進對照表（開單被拒或失敗、整批略過），違反「每一筆都有一列」。
- Step 5b 的順序與分支：兩筆發現對到同一列沒開過的列會開出兩張；`legacy` 是 `null` 時的做法自相矛盾；多張 issue 共用報告時，開 issue 排在決定歸屬之前。
- 資料的邊界：查不到帳號時 `read` 丟掉可以比對的列；`filed` 是 `null` 的列重寫後讀回不一樣；舊留言的匯入把程式碼區塊與行內引用的號碼收進來；多種壞資料仍以 traceback 結束。

## Root Cause

第一輪修正逐項補，每加一個欄位或鍵就多一組沒檢查的邊界。這一輪改成關掉整類：任何例外都走同一個出口、`read` 不依賴帳號、匯入只認開頭那串號碼。

## Proposed Solution

- `followup-ledger.py` 任何失敗都印一行 `status: error` 的 JSON、結束碼 3。留言檔先驗型別再取值；兩列同一個 issue、titles 檔不合格的值都拒絕。
- `read` 不需要帳號就回 `rows` 與 `legacy`，查不到時 `editable` 是 `null`；`apply` 查不到帳號才失敗。
- 每一列都寫出 `filed`；`filed` 不能早於那一列第一次出現的輪次。
- 匯入：`Filed:` 只收緊接在後的那串 issue 號；程式碼區塊照開頭的符號與長度結束；縮排三格以內的標題算小節結束。
- 新的 outcome `not-filed`，帶原因；整批略過時每一筆仍各有一列。備註欄不截斷原因。`retitle` 可以改既有列的原因。
- Step 5b：先決定每一筆屬於哪一張、再對應、再開；同一列沒開過的只進一次 checkpoint；`legacy` 是 `null` 時不開也不貼；值含單引號時的寫法；Step 0 的清單同步。

## Non-Goals

- #768（開單後中斷、兩輪同時改寫）、#771（以 `author_association` 當成寫入權）、#766（表格裡的 Markdown 與 HTML，含備註欄的原因）。

## Success Criteria

`scripts/tests/followup-ledger/test.sh` 通過；`verify-external-writes`、`verify-scratch-paths`、`skill-description-contract` 通過；`spec-change.py links` 印 `ok`。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code: `plugins/issue-driven-dev/scripts/followup-ledger.py`、`plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`、`plugins/issue-driven-dev/skills/idd-verify/SKILL.md`、`plugins/issue-driven-dev/CHANGELOG.md`
