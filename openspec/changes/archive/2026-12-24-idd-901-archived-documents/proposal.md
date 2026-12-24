**GitHub-side tracker**: #901

## Problem

封存了的 change 文件只增不改，但 reviewer 的規則沒有寫，所以照常把裡面與程式不符的句子報成要修的問題。那一列沒有人能修，下一輪再報一次，或變成沒有事情可做的 follow-up issue。

## Root Cause

`scripts/lib/reviewrules.py` 沒有這一條，而封存的檔就在受審的 diff 裡。

## Proposed Solution

- 每一席的規則寫明：封存的文件不改寫，與程式、測試或規格不一致不是 finding；主規格也錯時報在主規格上。
- 與其他規格規則同一組，宣告免除規格檢查時不放。

## Non-Goals

- 不另外規定封存文件的更正要留在哪裡。

## Success Criteria

- 六席的規則都有這一條；宣告是 legacy、third-party clone、declined 時沒有。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/CHANGELOG.md
