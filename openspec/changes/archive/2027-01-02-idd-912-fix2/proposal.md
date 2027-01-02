**GitHub-side tracker**: #912

這個 change 也修正 #913 與 #915 的規格。三張 issue 在同一條 branch 上，第二輪審查找到的問題在同一段程式裡。

## Problem

- 工作樹裡有一個特別的檔名（中間有 carriage return、`-->`，或換行之後接標題）時，`archive-settle` 認不得這個 change 的 trace 區塊。區塊裡每一個私人檔名都留在要 commit 的規格裡，程式仍回 `ok`。
- requirement 的內文有 `###` 小標題時，`archive-settle` 看不到小標題後面的區塊：舊的區塊照樣消失，新的寫在 requirement 的中間，或多寫一個。
- HEAD 的圍欄沒有關上、而 change 把它關上時，圍欄後面的舊區塊消失，輸出沒有提到。
- 規格有幾句話與程式不一致：圍欄裡的區塊算不算、標題指的是什麼、`--!>` 會不會結束區塊、Swift 版多長的文字會碰到步數上限。

## Root Cause

- 第一輪的修正讓樣式看每一行的內容決定區塊到哪裡為止，認不得時程式不說。
- 找區塊與放區塊用的是連結檢查的讀法：requirement 到任何 `#` 到 `###` 的標題為止。Spectra 換掉的是到下一條 `### Requirement:` 或 `##` 標題為止的全部內容。

## Proposed Solution

- `archive-settle` 比較每條 requirement 在 trace 區塊之外、屬於區塊開頭或結尾的行。比 delta（沒有的話比 HEAD）多，就回 `mismatch`，說出 capability 與 requirement，不寫任何東西。
- 區塊的一行裡可以有 carriage return。
- 找與放 trace 區塊時，requirement 延續到下一條 `### Requirement:` 或 `##` 標題。
- HEAD 的圍欄沒有關上時，不見的舊區塊列進 `trace_missing`。
- 規格的說法改成程式做得到的程度。

## Non-Goals

- `links` 讀 requirement 的範圍不變：`###` 標題後面的內文不比對，改動之前就是這樣。
- 檔名裡有換行、而換行之後的字不會中斷區塊時，那後半個名字仍會留在區塊裡。改動之前就是這樣。
- 樣式不再多列別的寫法。

## Success Criteria

- 上面的每一種檔名，不是兩個名字都拿掉並列在 `untraced`，就是回 `mismatch` 而檔案不變；用真的 Spectra 封存之後也一樣。
- 內文有 `###` 小標題時，舊區塊回來，新區塊在 requirement 的結尾，而且只有一個。
- 隨機產生的規格上，兩版程式的回答相同。

## Impact

- Affected specs: `spec-on-every-issue`, `swift-executable`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/spec-change.py, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift, plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py, plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json, plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh, plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py, plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/CHANGELOG.md
