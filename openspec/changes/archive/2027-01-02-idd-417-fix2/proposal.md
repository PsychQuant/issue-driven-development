**GitHub-side tracker**: #417

## Problem

#417 的 verify 第 2 輪有一個 Blocking：審還沒 commit 的改動時也會接著做舊的一輪，而沒有 `git add` 的檔改了看不出來。已經修好的 HIGH 因此還會進報告。

同一輪另外找到：

- 比對不看標記的名稱。留著的一輪的標記被改成一句話，仍說相同。
- 只剩 Devil's Advocate 或 Codex 沒有做完時，仍說可以接著做。
- `resumable` 把席次寫的名稱原樣交給 coordinator。
- 席次只在探針資料夾裡工作時，那一輪 60 分鐘後仍會被接走。
- `why` 把別的 repo 裡同號碼的 issue 說成這一張。
- 規格和程式不合：讀不到版本的引擎其實不會用；附件比的是清單，不是內容。
- 規格沒有寫到：新指令拒絕的情形、`partial` 的兩個上限。

## Root Cause

這個機制一項一項列出什麼不同就不接，沒有先寫下它要保證什麼。所以每一輪都找得到一種沒列到的輸入。

## Proposed Solution

先寫下一條性質：每一項輸入都相同才接著做；輸入比對不出來的審查，一律不接。

- 席次會讀 checkout 裡的檔。所以準備一輪時，`history` 記下 checkout 是不是剛好停在受審的 head、沒有還沒 commit 的東西。不是的話，`resumable` 不找，`partial` 也不說可以接著做。還沒 commit 的改動、`--file`、`--dir` 都由這一條擋下，原來另外判斷有沒有 `history.json` 的那一段拿掉。
- Devil's Advocate 讀的是其他席次的結論，那些席次會重做，所以它的輸入不會相同，不算數。Codex 這次不一定會跑，也不算數。
- 標記只有後面 24 個隨機字元可以不同。
- 審查規則比固定的六個檔，不再列目錄找檔名。
- `resumable` 只回有幾席接著做，不回名稱，也不再回做完的席次。
- 自己的探針資料夾裡的變動也算有人在用。

## Non-Goals

- 不替還沒 commit 的改動或檔案做指紋：比對不出來就從頭跑。
- 不比對 git 忽略的檔。附件的內容不同時，`process-attachments.sh` 會用另一個檔名，清單就不同。

## Success Criteria

- 八種 checkout 的狀態，用真的 `history`、`partial`、`resumable` 各走一次：只有剛好停在受審的 head、沒有別的東西時才接著做。
- 300 則隨機的 issue 加上改掉標記名稱的一種：只有隨機字元不同才接著做。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/enginerecords.py, plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/verify-round/checkpoint.sh, plugins/issue-driven-dev/CHANGELOG.md
