**GitHub-side tracker**: #781

## Problem

#781 的 verify 第 2 輪（結論 FAIL）指出，`record` 收文字的方式和規格、和原本的 bash 仍然不同：

- 使用者用自己的話回答，而那一行帶 tab、以 `-` 開頭、或不是 UTF-8 時，`record` 拒絕它。規格寫的是照原文寫。同樣的檢查也擋下備註，以及名稱以 `-` 開頭的相對 `--cwd`。
- 回答裡有 `->` 時被當成沒有換掉的 placeholder，`SKILL.md` 沒有說這時怎麼辦。
- `--note` 給兩次時只留最後一個，沒有任何提示。規格也沒有說 `--note` 會寫下什麼。
- 幾種 `detect` 沒有寫過的檔案仍以 traceback 結束，或被收下並送出。
- 「執行的資料夾已經被刪掉」的測試沒有在那裡跑 `record`。

## Root Cause

- 收哪些文字從來沒有寫成一條性質。第 1 輪只補了當時提到的例子，控制字元、`-` 開頭與編碼各在程式的不同地方被擋。
- `SKILL.md` 把選項和值分開寫（`--choice '…'`），以 `-` 開頭的值因此被當成選項。
- 檢查答案檔時只在要問人的情況看型態，也沒有看兩個欄位是不是 list。

## Proposed Solution

- 規格先寫一條性質：`--choice` 與 `--note` 收任何一行文字，照原文寫。只拒絕三種：帶換行的、空的、帶 `<` 或 `>` 的。一張表列出兩份報告提過的每一種輸入，測試照表跑。
- 不是 UTF-8 的位元組寫成 U+FFFD。`gh-egress.sh` 只送 UTF-8，照原樣交給它會以 12 被拒，紀錄就沒有了；原本的 bash 正是這樣。
- `SKILL.md` 的兩個指令與說明都寫成 `--name='value'`。有 `->` 時改寫成 `→`。
- `--note` 可以給多次，每一個寫一行。
- 答案檔缺了 `record` 要讀的東西時，一律以 2 結束。

## Non-Goals

- 帶 `<` 或 `>` 的文字維持拒絕。這是第 1 輪的決定：每一個參數用同一條規則認 placeholder。
- 名稱以 `-` 開頭的 `--cwd` 不會讓外掛的掃描變得能用。`detect` 有答案，內容和原本的 bash 相同：`not determined`。
- 用真的 `gh-egress.sh` 時，在被刪掉的資料夾裡仍然留不下紀錄（報告第 7 列）。原因在 `scripts/lib/egress_body.py`，搬動前就是這樣，留給另一張 issue。

## Success Criteria

- 表裡的每一種文字，在 bash 與 zsh 各當成回答與備註跑一次，結果都照表寫的；寫得進去的那幾種，留言和原本的 bash 相同。
- 兩個 `--note` 都在留言裡。

## Impact

- Affected specs: `distribution-detection`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/distribution-sync.py, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/scripts/tests/distribution-sync/test.sh, plugins/issue-driven-dev/CHANGELOG.md
