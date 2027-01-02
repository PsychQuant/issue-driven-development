**GitHub-side tracker**: #912

## Problem

`spec-change.py links` 把只換了 trace 註記的 requirement 也當成改過。一張只修正註記的 issue 因此收到一批不屬於它的 `missing`，全部是改動之前就缺的測試標記，reviewer 要自己查出它們早就存在。

## Root Cause

- `cmd_links` 比對的是整段文字，trace 註記也在裡面。同一支程式比對 delta 與主規格時，會先拿掉註記、空行、分隔線與行尾空白，`links` 沒有用那個做法。

## Proposed Solution

- `links` 比對前先拿掉同樣的東西，用的是既有的函式：Python 版的 `plain_text`，Swift 版的 `Delta.compared`。

## Non-Goals

- 不改「Added and modified requirements carry an executable check」那一條，只新增一條說明怎樣算有改。
- 不改 `plain_text` 對程式碼圍欄的處理：圍欄裡當例子的註記也會被拿掉，這一點寫進 Example。

## Success Criteria

- 只換註記裡的檔案時 `links` 回 `ok`；內文也有改時仍然回 `missing`。
- Python 版與 Swift 版的回答相同。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/spec-change.py, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift, plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh, plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py, plugins/issue-driven-dev/CHANGELOG.md
