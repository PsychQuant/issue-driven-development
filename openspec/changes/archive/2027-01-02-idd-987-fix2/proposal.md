**GitHub-side tracker**: #987

## Problem

#987 的 verify 第 2 輪找到兩件事：

- 審檔案時（`--file`、`--dir`），`attachments` 把受審的文字當成 git 的 diff 來讀。有一行以 `diff --git ` 開頭時，引擎拿不到附件清單；那一行剛好寫著附件的路徑時，附件被說成是改動帶來的。manual fan-out 的席次用 `lens-prompt --no-range`，沒有這個問題。
- 規格檢查的結果用哪一種規則，規格沒有寫。

## Root Cause

- `attachments` 不知道這一輪有沒有 git 範圍，也沒有地方可以說。它在 `history` 之前跑，所以不能看 `history.json` 在不在。
- 寫規格時漏了這一份資料。

## Proposed Solution

- `attachments` 多一個 `--no-range`，和 `lens-prompt` 的同名參數一樣；`SKILL.md` 在 `BASE_SHA` 是空的時候帶它。
- 規格加一句：規格檢查的結果也是資料，說到它時用第一種規則。

## Non-Goals

- 不改規格檢查那一段自己的文字。

## Success Criteria

- 受審的檔案裡有像 diff 的行時，引擎的附件清單和 prompt 裡的相同。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/verify-round/test.sh, plugins/issue-driven-dev/scripts/tests/verify-round/checkpoint.sh, plugins/issue-driven-dev/CHANGELOG.md
