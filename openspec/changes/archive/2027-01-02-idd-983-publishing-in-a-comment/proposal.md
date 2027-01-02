**GitHub-side tracker**: #983

## Problem

close stage 合併或 push 之前會問：這一步會不會讓某個 workflow 發佈東西。它在 workflow 與它帶到的每個 script 裡搜尋 `gh release`、`npm publish` 之類的字，註解裡的字也算。一個存放庫的 CI 跑測試，測試帶到建置用的 script，那個 script 的一行註解寫了 `gh release create`，結果那個存放庫的每一張 issue 都停下來等人合併。停下的原因只寫出 workflow，沒有寫是哪一個 script 的哪一行。

## Root Cause

- `scripts/lib/workflows.py` 把每個檔案當成一整段文字來搜尋，註解、印出來的字與真正的指令沒有分別。
- 它只回傳比對到的字，檔名與行號在那裡就丟了。

## Proposed Solution

- 新的 `scripts/lib/shellcomments.py` 找出 shell 與 Python script 裡確定是註解的範圍。只要有一點不確定，就回答不知道，整個檔案的字照算。YAML 只認整行的註解，而且那一行不含引號、反引號、`$`、反斜線、`&` 與 `|`。
- 搜尋與跟進 script 都在去掉註解的文字裡做。停下的原因寫出檔案、行號、比對到的字，以及從 workflow 走到那裡經過的檔案。
- 只印出來的字、只被測試搜尋的 script，從文字看不出會不會執行，照舊算發佈。使用者看過之後，可以在自己沒有被 git 追蹤的 `.claude/.idd/local.json` 用 `not_publishing` 列出不會發佈的 workflow。這個聲明只涵蓋這次改動沒有碰到的檔案：放著那些字的檔案，或從 workflow 走到它的任何一個檔案有改，就照樣停下。
- 合併與 push 的結果寫出哪些地方因為聲明而沒有算。
- rest mode 接手 open PR 之前問的是同一件事，也讀同一份聲明。

## Non-Goals

- 不做「這個存放庫一律不自動合併」的設定（#460），也不讀被 git 追蹤的設定檔。
- 不改「哪些字算發佈」的清單，不改 script 要放在哪些資料夾才會被找到。
- 不讀 JavaScript、Ruby、Makefile 的註解：那些字照舊算。

## Success Criteria

- issue 的重現步驟在改動之後不再停下，真正的 `gh release create` 仍然停下，並寫出檔案與行號。
- 手寫的例子、外掛自己的每個 shell script，以及 12,000 個隨機組出來的 script，去掉註解前後，bash 解析出來的內容都相同。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `local-ci-gate`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/shellcomments.py, plugins/issue-driven-dev/scripts/tests/publishing-workflows/test.sh, plugins/issue-driven-dev/scripts/tests/publishing-workflows/comments.py, plugins/issue-driven-dev/scripts/tests/publishing-workflows/walk.py
  - Modified: plugins/issue-driven-dev/scripts/lib/workflows.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/lib/ghread.py, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/lib/configsource.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/config-source/test.sh, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md
