**GitHub-side tracker**: #983

## Problem

#983 的 verify 第 1 輪找到三類問題：

- 有些會執行的指令被當成註解，改動前會停的合併因此放行。bash、dash、zsh、Ruby 與較新的 Python 各有各的寫法，YAML 的 `run:` 區塊又能放任何一種語言。拿掉註解還會讓前後兩行接成檔案裡沒有的指令，造成新的誤擋。
- 停下的原因漏掉位置：同一個檔裡相同的字只寫第一處，rest mode 又把原因切在 300 字。
- `not_publishing` 看不到執行權限的改變，也看不到經由迴圈、`make` 或變數呼叫的檔案。

## Root Cause

- 什麼是註解，要看哪一個程式、哪一個版本來讀。從檔案的文字分不出來，每補一種寫法就又出現另一種。
- 聲明只拿走得到的檔案比對文字，沒有看這次改動碰到的其他檔案。

## Proposed Solution

- 不再分辨註解。字寫在哪裡都算，和 #983 之前相同。issue 自己寫明，分不出註解時改由存放庫聲明某個 workflow 不發佈，而且停下的訊息要寫出檔案與行號。
- 停下的原因與合併的結果寫出每一處的全部行號，不截斷。rest mode 留給人的 PR 保留完整的原因。
- 聲明過的 workflow，這次改動碰到那個檔、通往它的檔，或任何一個提到它檔名的檔，就照算。碰到包含改內容、新增、刪除與改執行權限。看不到的情況寫進規格與 `config-protocol.md`。
- 只有聲明真的有用時，停下的原因才提到它，並寫出設定檔的完整路徑，說明由人看過之後決定。

## Non-Goals

- 不分辨註解，也不分辨只印出來的字。
- 不搜尋迴圈、`make` 或變數呼叫的檔案，和 #983 之前相同。
- rest mode 記錄 issue 停下的原因時仍然切在 300 字：完整的原因在那次 run 的結果檔。

## Success Criteria

- issue 說的存放庫加上一行 `not_publishing` 之後，和那個 script 無關的改動可以自動合併。沒有加的時候仍然停下，原因寫出註解與 `echo` 的行號。
- verify 第 1 輪第 5、6、7 列的每一個重現步驟都會停下，並寫出位置。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Removed: plugins/issue-driven-dev/scripts/lib/shellcomments.py, plugins/issue-driven-dev/scripts/tests/publishing-workflows/comments.py
  - Modified: plugins/issue-driven-dev/scripts/lib/workflows.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/lib/ghread.py, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/tests/publishing-workflows/test.sh, plugins/issue-driven-dev/scripts/tests/publishing-workflows/walk.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/config-source/test.sh, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md
