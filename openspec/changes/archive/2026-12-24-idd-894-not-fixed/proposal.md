**GitHub-side tracker**: #894

## Problem

第 2 輪起，`settled.md` 把上一輪每一列 In-scope fix 都標成 `fix claimed`，只要那一輪之後有 commit。修正輪決定不修的列也被說成聲稱已修，reviewer 去查一個沒有人聲稱過的修正，再報一次同一列。

## Root Cause

`verifyhistory.py` 的 `mark()` 只看 Action 與有沒有 commit，沒有讀修正輪的 plan。

## Proposed Solution

- 修正輪的 plan 可以寫 `**Not fixed**: row <n>, <原因>`，一列一行。
- LOW、INFO、P3 的 In-scope fix 標成 `not fixed` 並附原因；Blocking 與高於 LOW 的標成 `open`，也附原因。
- reviewer 的規則寫明 `not fixed` 除非原因不成立，不必再報。
- coordinator 把 `not fixed` 的列抄進下一份報告，`check` 擋下少了這種列的報告：它仍算數，也仍會被開成 issue。

## Non-Goals

- 不決定哪些 In-scope fix 一定要修（#891）。沿用合併的現有界線：高於 LOW 的會擋下合併。
- 不加 `history` 的參數。

## Success Criteria

- plan 留著不修的 LOW 列標成 `not fixed`，其他列照舊標成 `fix claimed`。
- 沒有一種寫法能讓高於 LOW 的列不再被報。
- 留著不修的列不會從下一份報告消失。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/verifyhistory.py, plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/references/fix-rounds.md, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/CHANGELOG.md
