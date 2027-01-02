**GitHub-side tracker**: #417

## Problem

#417 的 verify 第 3 輪有一個 Blocking：IDD 自己留在 checkout 裡的檔（沒有追蹤的 `local.json`、下載的附件、`routing-stats.jsonl`）讓中斷的一輪永遠接不下去。報告寫 `Convergence: going round`：上一輪的修正又帶來這一輪的問題。

同一輪另外找到：

- 只有留著的那一輪比對不出來時，印出的原因是錯的。
- 探針資料夾裡有太深的樹、又沒有標記的一輪接不下去。規格沒有寫，原因還說 0 分鐘前有變動。
- 標了 `skip-worktree` 或 `assume-unchanged` 的檔改了看不出來。
- 換了 model 或 lens 的文字，仍說每一項輸入都相同。
- 原因會重複一個 `new` 不會取的目錄名稱，那裡可以有席次選的字。
- `verify-round` suite 接近預設的時間上限。

## Root Cause

上一輪寫下的性質是「每一項輸入都相同」，而「輸入」沒有說是誰讀得到的什麼。於是 IDD 自己的檔也被算進去，git 不看的檔則沒有算。

## Proposed Solution

把性質改寫成一句：**席次讀得到的東西相同，才接著做。** IDD 交給席次的檔逐一比對；checkout 裡除了受審的 commit 還有什麼，決定其餘的部分。

- IDD 自己的檔是規格裡的一個封閉清單，程式裡是一個常數。和 `/idd-all` 開 branch 之前問的清單相同，多了 `routing-stats.jsonl`，附件只算直接放在 `issue-<N>/` 裡的檔。
- 這些檔的內容會改變席次讀到的東西時，照樣比對：`verify_forbidden` 在審查規則裡；附件清單後面多一行，寫一個 SHA-256，代表列出的全部附件的內容。
- git 不看的檔當成改過的檔，用同一個清單判斷。
- 兩個方向（留著的、這次的）用同一個原因。`resumable` 原來替這次的一輪另外準備的那個原因拿掉。
- 不知道什麼時候有變動時，原因就這樣說。不走得更深。
- 哪幾席接著做由引擎決定，回答只說有幾席存了結果而沒有做完。
- 只認 `new` 會取的名稱。

## Non-Goals

- 不改 `/idd-all` 的清單。它還沒有 `routing-stats.jsonl`，另外記下。
- 原因不寫出是哪個檔：席次可以在 checkout 裡建一個名稱像指令的檔。它請使用者看 `git status`。
- 不比對 git 忽略的檔，附件除外。

## Success Criteria

- 一張表，每一種 checkout 的狀態各放在三個位置（留著的一輪、這次的、兩輪都是），用真的 `history`、`partial`、`resumable` 走過：只有 IDD 自己的檔時接著做，其餘都不接，而且原因相同。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/verify-round/beside.py, plugins/issue-driven-dev/scripts/tests/verify-round/timeout
  - Modified: plugins/issue-driven-dev/scripts/lib/enginerecords.py, plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/verify-round/checkpoint.sh, plugins/issue-driven-dev/scripts/tests/verify-round/test.sh, plugins/issue-driven-dev/CHANGELOG.md
