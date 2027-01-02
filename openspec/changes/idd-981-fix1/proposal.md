**GitHub-side tracker**: #981

## Problem

#981 的 verify 第 1 輪找到：檔案改了名，第三輪仍然可能回 `no loop seen`。路徑是 `pkg/__init__.py`、`src/__tests__/day.js` 或有全形字元時都會這樣，規格卻沒有寫這個例外。同一輪另外找到：`next` 的原因與規格對不上，幾處文字對刪掉特例的順序說法不同，有兩項檢查沒有涵蓋它們標記的 Example。

## Root Cause

- 「Rounds so far」表格直接寫出路徑，GitHub 把它當成 Markdown 來畫：`__init__` 變成粗體，底線不見。讀報告時還會把全形字元換成半形。讀回來的路徑因此不是 git 裡的那一個，`with_gone` 與「同一個檔案」的比對都認不出來。
- coordinator 寫的位置原樣存下，`./guard.py` 與 `guard.py` 就成了兩個檔案。
- `next` 停下的原因假設上一次修正寫過 requirement，但答案是「不是同一條規則」時沒有寫。

## Proposed Solution

- 報告裡的路徑一律用 git 的名稱，寫在 code span 裡；從舊報告讀回來的路徑，換成那一輪的 commit 裡 git 的名稱。類別也寫在 code span 裡，因為它同樣要比對。
- 原因要列出檔案時，選檔案最少的那一組：一直在同一個檔案的缺陷，不說成搬走了。
- `next` 的原因補上「看到檢查失敗」，停下的原因不再說上一次寫過 requirement。
- 特例的程式在看到檢查失敗之後才刪，各處寫成同一個順序；`**Rule**:` 那一行沒有 plan 可寫時，為它貼一則。

## Non-Goals

- 不替每一種路徑各加一個情境：涵蓋它們的是一條總括的要求與一個隨機測試。
- 已經貼出、沒有 code span 的報告照樣讀，但被畫成別的樣子的路徑救不回來。
- 不改 `next` 什麼時候停下、什麼時候合併。
- #981 的第 4 點仍然不在這裡。

## Success Criteria

- 40 個隨機的檔名經過三輪的 `check` 與 `history`，第三輪的表格列出的都是 git 裡的名稱；其中 8 個各審一次，不論改了名或留在原處都回 `going round`。
- 一般的改名、重寫，以及沒有 code span 的舊報告，答案和以前一樣。

## Impact

- Affected specs: `idd-verify`, `idd-pr-hitl-modes`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/verify-round/any-path.py
  - Modified: plugins/issue-driven-dev/scripts/lib/verifyhistory.py, plugins/issue-driven-dev/scripts/lib/stopmode.py, plugins/issue-driven-dev/references/fix-rounds.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh, plugins/issue-driven-dev/CHANGELOG.md
