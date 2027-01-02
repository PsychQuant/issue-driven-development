**GitHub-side tracker**: #983

## Problem

#983 的 verify 第 3 輪擋下兩項，和前兩輪是同一類：workflow 聲明過之後，有些改動讓發佈的指令開始執行，合併卻放行。報告寫 `Convergence: going round`。

- 改動把 `npm publish` 寫進 `./release.sh`、`yarn run deploy` 的 `package.json` 或 `make build deploy` 的 makefile，照樣合併。
- 走到的資料夾或 action 資料夾裡，別的檔的檔名沒有找，規格卻說會算。

另外，停下的原因可能建議聲明一個清單不接受的檔；在 IDD 開的 clone 裡停下時，只叫人改那份複本；「不搜尋」的寫法沒有列全；同一份規格的另一條 requirement 沒有寫聲明的例外。

## Root Cause

上兩輪的做法是從改動的文字去猜它會不會通往那段字：找檔名、找資料夾、找工作的名稱。寫法沒有窮盡，每一輪都能再找到一種沒有的。

## Proposed Solution

- 聲明過的 workflow 視為不發佈，只有兩種改動例外：碰到 workflow 或搜尋時真的打開過的檔，或在 Markdown 以外的任何檔加上一行發佈的字。讀不到的照舊停下。
- 從改動的文字找檔名、資料夾與工作名稱的程式全部拿掉。
- 看不到的情況用一句話寫明：只讓原本就有的指令開始執行，而且沒有碰到打開過的檔。
- 清單接受 `.github/workflows` 底下的每一個檔，和停下的原因寫得出來的一樣。
- 讀的是 clone 的複本時，原因同時寫出主工作目錄的那一份。
- 補全「不搜尋」的清單；requirement「Clean verify leads to merge and close」寫明例外。
- 註解與只印出來的字照算發佈，這個選擇與它的依據寫進規格。

## Non-Goals

- 不增加會跟進的寫法：#983 之前就不跟進的，照舊不跟進。
- 不分辨註解與會執行的指令。

## Success Criteria

- verify 第 3 輪第 1 列的每一種寫法，加上 `npm publish` 時都停下，原因寫出那個檔。
- `lib/workflows.py` 與 `close-stage.py` 的程式比這一輪之前短。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/workflows.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/tests/publishing-workflows/walk.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/config-source/test.sh, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md
