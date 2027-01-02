**GitHub-side tracker**: #987

## Problem

#987 的 verify 第 3 輪第 5 列：`BASE_SHA` 是空的時候，`SKILL.md` 就當成審檔案，對 `attachments` 帶 `--no-range`。同一個檔在別處把空值當成「沒有傳到這個 shell」。真的是後一種時，改動自己帶來的附件會被列成需求，用較寬的規則，沒有任何提示。

## Root Cause

第 2 輪的修正用「有沒有起點」代替「審的是什麼」。這兩件事不一樣。

## Proposed Solution

- 照輸入的種類決定：`--file`、`--dir`（Step 0.5 的 file mode）時在同一個 shell 裡設 `FILE_MODE=yes`，才帶 `--no-range`。
- 沒有設就當成有 git 範圍。忘了設時，清單用較嚴的規則，或說做不出來，不會變寬。

## Non-Goals

- 不改 `show-text` 與 `history` 在 `BASE_SHA` 是空的時候略過的做法：那在這次改動之前就有。

## Success Criteria

- 把 `SKILL.md` 的那幾行原樣執行：起點是空的、沒有設 `FILE_MODE` 時，改動帶來的附件仍用較嚴的規則。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/scripts/tests/verify-round/checkpoint.sh, plugins/issue-driven-dev/CHANGELOG.md
