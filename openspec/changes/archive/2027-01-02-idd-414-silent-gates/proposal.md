**GitHub-side tracker**: #414

## Problem

每次 Bash 呼叫都是新的 shell，SKILL.md 的一個 bash 區塊讀不到另一個區塊設的變數。PR #854 改好了六個閘門，其餘的照字面執行時仍然讀到空值：有的檢查沒有跑就以 0 結束，有的印出沒有發生的事。掃描這種讀取的測試又放過了三種寫法（別的區塊定義的 function、`$@`、沒有標語言的區塊），而且有五個 skill 不檢查。

## Root Cause

區塊之間靠 shell 變數與 function 傳值，而它們不會留到下一次呼叫。空值不一定報錯：`[ -z "$NUMBER" ] || check` 會跳過檢查，迴圈跑零次也以 0 結束。

## Proposed Solution

- 掃描器多看三種讀取，取消例外名單，五個 skill 各有自己的上限。
- `block-values.py` 多六種值：`pr`、`sha`、`branch`、`axis`、`mode`、`yesno`；同一種可以給兩次以上，`issues` 除外。
- 十四個照字面執行會安靜通過或說錯話的區塊改成自己帶值，要給後面用的結果印出來；問使用者的那一句移到區塊後面的說明。

## Non-Goals

- `idd-implement` Step 5.5（推送 branch、開 PR）：另有自己的 PR，因為它要的不只是值。
- `idd-all` 的六個區塊（Step 0.5、Step 0.5.1、Phase 6 的 Action items）：別的 branch 正在改同樣的區塊，留給第 6 批。
- `idd-verify` 的長區塊，以及其餘 skill 剩下的讀取：之後的批次。
- `idd-all-chain`：#457 會移除這個 skill。

## Success Criteria

- 改好的每一個區塊，在 bash 與 zsh 的新 shell 照字面執行會停下並說哪裡沒有填；填入後會真的判斷。
- 每個 skill 都有上限，讀取變多時測試失敗。

## Impact

- Affected specs: `skill-block-values`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/skillblocks.py, plugins/issue-driven-dev/scripts/tests/self-contained-gates/idd-close.sh, idd-implement.sh, idd-issue.sh, idd-update.sh, idd-verify.sh
  - Modified: plugins/issue-driven-dev/scripts/block-values.py, plugins/issue-driven-dev/references/self-contained-blocks.md, plugins/issue-driven-dev/scripts/tests/cross-block-vars, plugins/issue-driven-dev/skills/idd-close/SKILL.md, idd-implement/SKILL.md, idd-issue/SKILL.md, idd-update/SKILL.md, idd-verify/SKILL.md
