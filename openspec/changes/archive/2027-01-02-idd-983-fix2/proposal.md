**GitHub-side tracker**: #983

## Problem

#983 的 verify 第 2 輪擋下兩項，都是同一個問題：`not_publishing` 的聲明涵蓋什麼，規格沒有寫成一條性質。

- 聲明過的 workflow，改動把檔名從別的檔拿掉（例如迴圈的略過清單）時照樣合併，因為只看改動之後的內容。
- 找到的字只是一個名稱時（`npm run release:check`、`make release-check`、`scripts/release.sh`），改動改的是它所指的東西，也照樣合併。
- 看不到的情況沒有寫全，使用者照清單判斷會以為其餘都查過。
- 找檔名用子字串比對，`rebuild = 1` 也算提到 `bin/build`。

另外，停下的原因在設定檔不被接受時仍然建議寫進同一個檔；rest mode 記錄 issue 停下的原因時切在 300 字，而那時結果檔已經刪掉。

## Root Cause

聲明是人看過之後說的話，只對他看過的那幾個檔成立。第 1 輪把它寫成「跡象」的清單，每一輪都能再找到一個清單沒有的跡象。

## Proposed Solution

- 把聲明寫成一條性質：workflow 照現在的樣子不發佈。改動碰到 workflow、通往那段字的檔，或任何一個在改動前後提到這些檔名的檔，聲明就不算。其餘一律看不到，規格與 `config-protocol.md` 寫明。
- 找到的字是名稱時，它所指的檔算在路上：那個 script 或 action、npm script 的 `package.json`、make target 的 makefile。
- 檔名要整個字符合。名稱沒有點時，前面要有 `/`。
- 建議聲明的那一句只在聲明會有用時出現；原因說明聲明為什麼沒有算。
- rest mode 保留這一種原因的全部內容，issue 停下時也一樣。
- `idd-all-rest` 的規格寫明聲明過的例外。

## Non-Goals

- 不跟進引號裡的路徑、`VAR=path` 與 `uses: ./`：#983 之前就是這樣，規格這次寫明。
- 不看只決定指令會不會執行的檔，例如被 source 的設定檔。

## Success Criteria

- verify 第 2 輪第 1 列的前三種與第 2 列的三種重現步驟都會停下，原因寫出改到的檔。
- 第 1 列的後兩種寫在看不到的清單裡。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `idd-all-rest`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/workflows.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/tests/publishing-workflows/walk.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md
