**GitHub-side tracker**: #892

## Problem

`/idd-all` Phase 5 把模型寫的摘要、follow-up 與標題放在 shell 會展開的地方：摘要與 follow-up 在沒有加引號的 heredoc 裡，標題在雙引號裡。反引號與 `$( )` 要由模型逐一跳脫，漏掉一個，那段字就會被當成指令執行，PR 也少掉那一段。

## Root Cause

- 組 PR 正文的 heredoc 要代入 `${N}`、`${VERIFY_LINE}` 等值，所以不能加引號；由模型填的字也放在同一個 heredoc 裡，一起被展開。
- 區塊的註解只看沒有填過的範本，所以說它安全（#7）。

## Proposed Solution

- 模型填的三段文字各有一個加引號的 heredoc，寫到暫存檔，再讀進變數；shell 不展開裡面的任何字，模型也不必跳脫。
- 範本其餘部分不變，用變數代入這三段。變數的內容不會再被展開一次。
- 雲端、本機與 rest mode 都用同一個 `PR_TITLE` 與 `PR_BODY`，所以三條路一起改好。

## Non-Goals

- 不改 `idd-implement` Step 5.5 與 `references/pr-flow.md` 的範本。它們有同樣的寫法，不在 #892 的範圍。
- 不改送出 PR 的指令、隱私檢查與 `pr-check`。

## Success Criteria

- 三個 placeholder 填入含反引號、`$( )`、`${HOME}`、單引號與反斜線的文字，Phase 5 在雲端與本機都開出 PR，沒有任何一段被執行，每個字都原樣到 PR。

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/CHANGELOG.md
