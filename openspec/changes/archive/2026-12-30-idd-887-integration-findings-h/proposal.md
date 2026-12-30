**GitHub-side tracker**: #887, #420

## Problem

整合分支第二輪 verify 的發現：

- freshness 閘門讀的 `$PR`、`$GITHUB_REPO`、`$BRANCH` 是別的 shell 設的。空的時候它說 HEAD 移到了空的 commit、要求再審一輪，下一輪的結果也一樣；而且比對不上時以 0 結束。
- 受審的改動可以讓 git 對文字檔只印 `Binary files … differ`。跨模型那一席沒有檔案工具，prompt 卻說需要的都在裡面，那一席照樣算完成。
- 附件的表格或清單一律經過 Markdown parser 才寫進 body。PATH 上第一個 `python3` 沒有它時，檔案已經上傳或保存，issue 上卻沒有紀錄。
- clone 的標記指到的主資料夾只檢查「是資料夾」。主資料夾搬走後那裡有別的資料夾時，不上傳的設定就不見了。
- 別人的 PR 帶來的、被 git 追蹤的設定檔，可以解除上層的 `local`；PR 改了資料夾的名稱時，在主資料夾找不到對應的設定。

## Root Cause

- 閘門的區塊沒有帶齊自己要讀的值，也沒有分開「移動了」與「讀不到」。
- 沒有任何一步看 diff 裡有哪些檔沒有內容。
- `add_above` 直接在當時的 `python3` 裡執行，沒有像 `gh-egress.sh` 那樣往後找。
- 設定的查找沒有分「使用者自己的檔」與「commit 帶來的檔」，也沒有分「沒有設定」與「找不到對應的資料夾」。

## Proposed Solution

- 閘門用單引號帶齊五個值；讀不到 head 時說「沒有比對」；比對不上以非 0 結束。
- `verify-round.py show-text` 把文字檔的內容補進 `diff.patch`；補不了的檔由兩種 prompt 逐一點名，沒有讀到的記為 UNKNOWN。
- body 沒有 `## Current Status` 時不用 parser；有的時候依 PATH 順序找第一個裝了 parser 的 `python3`。
- 標記指到的資料夾要是 git 工作樹的最上層、`origin` 是同一個 repository，否則當成不在。
- 被追蹤的設定檔只能更嚴；主資料夾沒有對應的資料夾、而它底下有 `local` 時停下。

## Non-Goals

- 圖片、壓縮檔、UTF-16 檔的內容不放進 diff，只點名。
- `/idd-update`、`/idd-edit` 仍只用第一個 `python3`。

## Success Criteria

- 閘門缺任何一個它要讀的值時，說沒有比對並以非 0 結束。
- 受審的改動不能讓一個檔在沒有人讀過、也沒有人說出來的情況下通過審查。
- 被追蹤的設定檔、搬走的主資料夾、改名的資料夾，都不會讓設了 `local` 的 repo 上傳附件。

## Impact

- Affected specs: `idd-verify`, `issue-attachments`
- Affected code:
  - New: (none)
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/scripts/attach-upload.py, plugins/issue-driven-dev/scripts/lib/workdirs.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/references/verify-profiles.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/rules/process-attachments.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/verify-round/prompts.sh, plugins/issue-driven-dev/scripts/tests/verify-diff-freshness/test.sh, plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh
