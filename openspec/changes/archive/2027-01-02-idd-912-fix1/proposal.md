**GitHub-side tracker**: #912

這個 change 也修正 #913 與 #915 的規格。三張 issue 在同一條 branch 上，審查找到的問題在同一段程式裡。

## Problem

規格可以在圍欄裡只示範 trace 區塊怎麼開頭，不寫結尾。`spec-change.py` 把這種開頭也當成區塊，一路讀到後面真正區塊的結尾：

- `links` 不比對中間的內文，所以那一段改了也回 `ok`。
- `archive-settle` 跑第二次時，把中間的清單項目當成檔名刪掉，仍回 `ok`。被刪的可以是不在這個 change 裡的 requirement。
- `archive-settle` 放回區塊時，把這種開頭當成這個 change 的區塊，插在內文中間。這一項是這次修正時的隨機測試找到的。
- 一份規格有很多個這種開頭時，Python 版的 `links` 要跑好幾分鐘。

另外，主規格的圍欄沒有關上時，`archive-settle` 把區塊寫進圍欄裡，每跑一次就再寫一次。規格還有五句話與程式不一致。

## Root Cause

- 找區塊的樣式只看開頭與結尾，不看中間有沒有圍欄、標題或另一個開頭。
- `put_traces` 只看開頭行與下一行的 `source:`，不看那是不是一個完整的區塊。

## Proposed Solution

- 區塊的樣式只有一個，四個地方都用它：中間不可以有圍欄、標題、另一個開頭行，也不可以有別的註解結尾。圍欄裡完整的區塊照樣算，因為 Spectra 會把真的區塊寫進圍欄。
- 主規格的圍欄沒有關上時，`archive-settle` 回 `mismatch`，不寫任何東西。
- 檔名含 `--!>` 時不寫進區塊，因為 HTML 也在那裡結束註解。
- 規格的說法改成程式做得到的程度：檔尾沒有換行的檔、區塊前面的空行、沒有檔可以列的原因，以及「內文不同」是什麼意思。

## Non-Goals

- 主規格的行尾是 `\r\n` 時，這個 change 的區塊不會被改寫。改動之前就是這樣，另外處理。
- 不改「Added and modified requirements carry an executable check」的文字。「內文不同」的意思寫在比對的那一條，因為另一個開著的 PR 正在改原來那一段。

## Success Criteria

- 圍欄只示範開頭、示範到一半或結尾寫在檔名後面時，`links` 找得到內文的改動，`archive-settle` 跑兩次都不動那些內文。
- 隨機產生的規格上，兩版程式的回答都和逐行慢慢讀的結果相同。
- 圍欄沒有關上時回 `mismatch`，檔案不變。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - Modified: plugins/issue-driven-dev/scripts/spec-change.py, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift, plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py, plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json, plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh, plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/CHANGELOG.md
