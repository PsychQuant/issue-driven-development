**GitHub-side tracker**: #905

## Problem

verify 第 1 輪指出兩個 Blocking：

- `idd-implement` 的 Step 5 讀回來少了結尾，沒有任何提示；Step 5.2 與 Step 5.5 讀不到。
- `skill-section.py` 遇到巢狀的標題時要人用 `--from` 加行號，照做卻又被拒絕，例如 `idd-all` 的 `Phase 6`。

另外，幾個測試在內容壞掉時照樣通過，規格也沒有寫到其他的拒絕條件，以及 `--from` 從哪裡開始印。

## Root Cause

- `idd-implement` 的一個 bash 區塊裡還有 markdown 區塊，兩層都用三個反引號。裡面那一層的結尾提早結束了外層，之後的標題都落在程式碼區塊裡。
- 外層與內層兩個標題的那一節都包含那一行，程式兩個都留下，所以又回報有兩個。
- 「每一節都讀得到」的測試從受測的程式拿標題清單，只證明程式和自己一致。

## Proposed Solution

- 那個區塊的外層改用四個反引號。新的 requirement 禁止這種巢狀，測試檢查每一份 skill 的每一個程式碼區塊。
- `--from` 在巢狀的各節裡取最內層的那一節。標題前面的 `#` 有寫時，先取同一級的標題；「下一頁」的指令帶著 `#`，所以外層有同名的內層標題時也不會接錯。
- 不從標題開始的一頁，在最上面說明從哪一行開始、那一節從哪一行開始。
- 規格用一句話涵蓋其他的拒絕條件。
- 測試的標題清單改由 CommonMark 解析器讀出，另外加一個隨機產生 skill 的測試；其他看不出內容壞掉的測試改成比對全部。
- hook 用 `python3 -I` 啟動，讀不懂或巢狀太深的一行都只跳過那一行，印不出去時也以 0 結束。

## Non-Goals

- 不改長 skill 工作清單裡的步驟名稱：很多還開著的 branch 也在改那幾份檔案。名稱查不到時，程式會列出全部標題。
- 不改同一個 `hooks.json` 裡較早的三個 Python hook。

## Impact

- Affected specs: `skill-section-reader`, `user-rule-injection`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/skill-section/random-skills.py
  - Modified: plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/scripts/skill-section.py, plugins/issue-driven-dev/hooks/compact-skill-note.py, plugins/issue-driven-dev/hooks/hooks.json, plugins/issue-driven-dev/scripts/tests/skill-section/test.sh, plugins/issue-driven-dev/scripts/tests/skill-section/every-section.py, plugins/issue-driven-dev/scripts/tests/compact-skill-note/test.sh, plugins/issue-driven-dev/scripts/tests/session-start-commit-rule/test.sh, plugins/issue-driven-dev/scripts/tests/issue-write-back/test.sh, plugins/issue-driven-dev/CHANGELOG.md
