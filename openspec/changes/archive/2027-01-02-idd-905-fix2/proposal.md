**GitHub-side tracker**: #905

## Problem

verify 第 2 輪沒有 Blocking，有 10 個 In-scope fix。出貨的程式、hook 與 skill 沒有讓現在的使用者拿到錯誤的內容，問題在規格與測試：

- 規格有兩句話比程式做到的多：程式碼區塊裡的一行不算標題，放得進一頁的區塊不會被切開。在現在沒有一份 skill 用到的寫法上，兩句都不成立。
- 壓縮之後 hook 印的那一行，規格只寫了名稱與指令，沒有寫「先讀再做」。測試也沒有核對這一句。
- 幾個測試在程式壞掉時照樣通過，其中一個要求的結果和 CommonMark 相反。

## Root Cause

- 程式只讀 `#` 開頭的標題，以及圍欄在行首的程式碼區塊。規格寫得像是認得全部的 Markdown。
- 一頁要留空間給程式自己的第一行與最後一行，規格沒有提到這一點。
- 第 1 輪把長 skill 開頭那一段改成比對整段文字，hook 的那一行沒有一起改。

## Proposed Solution

- 規格寫明程式讀得懂哪些寫法、其他寫法可能出錯，並要求這個 plugin 的 skill 不使用會改變標題的其他寫法。已經有的「每一份 skill 的每一節」就是這一條的檢查，程式不加解析。
- 規格寫明分頁時為程式自己的兩行留空間，所以剛好放得下的區塊也可能被切開。測試用的區塊從 12,000 bytes 改成 27,000 bytes，把門檻改小的程式會失敗。
- hook 的 requirement 寫明那一行要說「先讀再做」與怎麼讀一節，測試比對整行。
- 測試補上：縮排的程式碼區塊、拒絕的原因、節的大小。
- 外層圍欄變長之後看不到那個區塊的兩支 suite，改成認得三個以上的反引號。
- Python 沒有 `O_NOFOLLOW` 與 `O_NONBLOCK` 的平台上，hook 照樣印那一行。

## Non-Goals

- 不讓程式認得清單項目、HTML 註解與底線標題：沒有一份 skill 用到，有人寫進去時 suite 會失敗。
- 不改長 skill 工作清單裡的步驟名稱，原因與第 1 輪相同。

## Impact

- Affected specs: `skill-section-reader`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/skill-section.py, plugins/issue-driven-dev/hooks/compact-skill-note.py, plugins/issue-driven-dev/scripts/tests/skill-section/test.sh, plugins/issue-driven-dev/scripts/tests/compact-skill-note/test.sh, plugins/issue-driven-dev/scripts/tests/skill-abort-defined/test.sh, plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh, plugins/issue-driven-dev/scripts/tests/session-start-commit-rule/test.sh, plugins/issue-driven-dev/CHANGELOG.md
