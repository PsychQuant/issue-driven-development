**GitHub-side tracker**: #578

## Problem

#578 的 verify 第 1 輪找到四項擋住合併的問題：

- 之後的報告有 CRITICAL 或 security 的列，`shape` 可能看不到，照樣少派席位。審的就是目前 head 的、審的 commit 已被 amend 的、讀不出審了什麼的、被同一個 commit 的另一份取代的報告都是這樣。
- `verify-round` 這個 suite 在 CI 超過時間上限。
- 缺了席位的完整一輪被當成完整，之後就可以少派席位。
- 放在 `openspec/changes/archive` 底下的程式不算行數，也不在交給 `fix-check` 的檔案裡，規格卻說每一行都有人讀過。

同一輪另外指出：#578 訂的標準是 MEDIUM 以上的發現不少於完整的一輪，量過的唯一一個樣本沒有達到，小修正輪卻已經是預設。其餘是條件比說明寬，或文字不再成立。

## Root Cause

- `small_fix` 只看 `collect` 留下的報告。`collect` 是為了給 reviewer 一份清單而寫的，略過對不上位置的報告，也不說略過了幾份。
- 一輪完不完整只看報告自己寫的兩個數字。那兩個數字是 coordinator 填的，做得到核對的 `check` 沒有核對。
- 條件逐項列出不該算的東西（封存的文件、沒有行數的檔、沒有寫出處的列），沒列到的就通過。
- 席位隨跨模型那一席改變，所以要多一個參數，而那個參數和那一席實際的結果可以不同。

## Proposed Solution

- 小修正輪預設關著，由使用者在自己的設定檔寫 `"verify_fix_rounds": "small"` 打開。這個欄位會減少審查，所以只認受審的 commit 帶不進來的那個檔。
- 看不清楚就派完整的一輪，不再加例外：之後的報告有一份不算數、diff 看不到某個檔的內容、Source 不只是席位名稱、需求或 decision 的摘要不同，都一樣。
- 行數算每一個檔，交給 `fix-check` 的是整個改動。
- `check` 核對過席位、`FINDING` 行、代審與跨模型的結果，才寫 `Review shape: full`；否則寫 `full, incomplete`，之後的輪不從它算起。
- 小修正輪固定是 `fix-check`、`requirements` 與 Devil's Advocate 三個 Claude 席位，也就是量過的那一種；跨模型那一席和完整的一輪一樣。

## Non-Goals

- 不再量更多舊的輪。要不要改成預設打開，由維護者在有更多樣本之後決定。
- 不判斷一列 finding 的內容是不是安全問題，只看是哪一席提出的；規格寫明這個界限。
- 不替封存的 change 文件另訂算法：帶著自己的 change 的修正多半超過 150 行，那一輪就是完整的。
- 沒有用真的 agent 從頭跑過一次小修正輪，合併後的第一次要由人看過。

## Success Criteria

- 沒有設定時，席位、報告與 #578 之前一樣。
- verify 第 1 輪重現過的每一種情況，都有一項檢查，改動之前失敗，之後通過。
- `verify-round` suite 有自己的時間上限。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/verify-round/timeout
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/scripts/lib/verifyhistory.py, plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/scripts/tests/verify-small-fix/test.sh, plugins/issue-driven-dev/scripts/tests/verify-round/prompts.sh, plugins/issue-driven-dev/scripts/tests/verify-findings-presence/test.sh, plugins/issue-driven-dev/scripts/tests/verify-diff-freshness/test.sh, plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/fix-rounds.md, plugins/issue-driven-dev/references/usecase-routing.md, plugins/issue-driven-dev/references/chain-flow.md, docs/commands.md, plugins/issue-driven-dev/CHANGELOG.md
