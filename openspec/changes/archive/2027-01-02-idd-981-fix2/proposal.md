**GitHub-side tracker**: #981

## Problem

#981 的 verify 第 2 輪找到：上一次修正寫的「報告用 git 的檔名」只在 repo 的最上層成立。

- 從子資料夾跑 `check` 時，報告寫的是從那個資料夾算起的路徑，檔案改名後認不出來；寫 git 的檔名反而被拒絕。
- checkout 經過符號連結時，絕對路徑被拒絕，以前會接受。
- 之前的報告寫成 `./a.py` 或絕對路徑時，讀回來的路徑沒有換成 git 的檔名，原本看得到的繞圈變成 `no loop seen`。
- 從 git 取來的檔名沒有檢查就寫進報告。兩個檔名讀起來相同、其中一個帶著換行時，報告可能壞掉。
- `Convergence:` 那一行的缺陷類別沒有寫在 code span 裡，`__init__` 交給 `next` 時少了底線。

## Root Cause

路徑有三處各自處理，各有各的起點：coordinator 寫的從 `--cwd` 算起，只比對文字；從報告讀回來的照原樣查；git 的清單也從 `--cwd` 算起。

## Proposed Solution

所有路徑走同一條規則：先當成 git 的檔名，從 repo 的最上層算起；沒有這個檔才看它在磁碟上指哪裡，從最上層算，再從 `check` 跑的資料夾算，路上的符號連結解開。報告放不下的檔名不列入。`### Rounds so far` 的其他 git 指令也從最上層跑，所以 `Size of the change:` 從子資料夾跑時也是整個改動。類別在原因裡也寫成 code span。

## 我們的選擇

- 從子資料夾寫的 `../lib/g.py` 收。同一個寫法兩種讀法都有檔案時，以 git 的檔名為準，因為 diff 與 reviewer 寫的就是它。
- 一個位置接得上前一輪的，仍然只有三種。缺陷搬到新的檔案、下一輪又回到第一個檔的舊行，而兩個檔都還在時，不算繞圈，規格寫明這一點。

## Non-Goals

- 不替哪一種寫法各加一個情境：它們是同一個隨機測試的輸入。
- 不改什麼時候停下、什麼時候合併。

## Success Criteria

- 隨機測試的三輪分別在子資料夾、符號連結與連結裡的子資料夾跑，每個位置隨機用一種寫法，第三輪照樣列出 git 的檔名，八個各審一次都回 `going round`。
- 之前的報告寫成 `./guard.py` 或絕對路徑時，改名之後仍然回 `going round`。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/verify-round/timeout
  - Modified: plugins/issue-driven-dev/scripts/lib/verifyhistory.py, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/verify-round/any-path.py, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/CHANGELOG.md
