**GitHub-side tracker**: #417

## Problem

#417 的 verify 第 1 輪有六個 Blocking，都在新加的機制裡：

- 同一個 session 用 `resumeFromRunId` 接著做的行為沒有寫進規格。
- 接著做的一輪沿用上一次 Codex 席位的紀錄，這次沒有跑也寫成做完了。
- `--file`、`--dir` 的審查接不回來，`partial` 卻說可以。
- issue 裡長得像隨機標記的文字改了，比對看不出來。
- 別的 session 正在用的一輪會被接走。
- Codex 做完而且有找到問題時，`partial` 印 0 個 finding。

另外有幾項較小的：之前各輪讀不到時沒有比對、字面的 `_#0` 能騙過比對、探針的 link 沒有核對、只有做完的席次時仍說可以接著做、規格少寫兩件事。

## Root Cause

- 比對把標記換成文字，而且換掉所有長得像標記的字，不分是不是 IDD 放的。
- 還有沒有人在用，只看引擎存檔的資料夾。
- 這個機制答應的比它做到的多。

## Proposed Solution

- 拿掉 `resumeFromRunId` 那一行。
- 接走一輪時，關於 Codex 席位的四個檔換成新的這一輪的。已經有 manual fan-out 的報告的一輪不接，因為那些報告會算成這一次的。
- 沒有 commit 的審查不問、不接，`partial` 也不說可以。
- 比對時只有 IDD 自己放的標記算標記，在資料裡面的不算；代表它的是數字，不是文字。
- 一輪的目錄裡任何變動都算有人在用，不再另外記「接走」的檔。
- `partial` 對 Codex 只印答案在哪個檔。
- `history.json` 整份比對；探針資料夾用 `remove` 的同一個檢查。

## Non-Goals

- 不支援接回 `--file`、`--dir` 的審查。
- 不把第一次做完的席次找到的東西帶進報告：那是引擎的規則，而且已經決定部分結果不當成報告。

## Success Criteria

- 六個 Blocking 各有一個修正前失敗的測試。
- 300 則隨機的 issue（種子固定）經過 `context` 與 `resumable`：只有標記不同才接著做。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/enginerecords.py, plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/verify-round/checkpoint.sh, plugins/issue-driven-dev/CHANGELOG.md
