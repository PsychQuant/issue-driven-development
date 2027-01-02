**GitHub-side tracker**: #913

## Problem

`spectra archive` 用 delta 的內文換掉一條修改過的 requirement 時，把先前的 change 留在它後面的 trace 區塊一起換掉。`archive-settle` 看著區塊不見，仍然回 `ok`，輸出裡也沒有提。要查一條 requirement 對應哪些程式與測試時，紀錄已經不在了。

## Root Cause

- `archive-settle` 比對主規格與 delta 時先拿掉註記，所以區塊不見不算差異。
- 改寫區塊的那一步只看主規格裡已經有的區塊。區塊不在時，沒有東西可以改。
- 它讀了 HEAD 的主規格，但沒有拿來比對區塊。

## Proposed Solution

- 對這個 change 修改或改名的每一條 requirement，拿 HEAD 的那一條來比，把少掉的區塊照原樣放回去。認區塊看 `source:` 那一行。
- 不論封存有沒有寫這個 change 的區塊，都放回去。
- 輸出加 `trace_written`，列出有放回區塊的 requirement。

## Non-Goals

- 不從歷史找回這個版本之前就掉了的區塊。
- 不限制一條 requirement 最多有幾個區塊。
- 新增的 requirement 不拿舊的區塊，就算它用的是同一個 change 剛改掉或移除的名稱。

## Success Criteria

- HEAD 有的區塊，封存並跑過 `archive-settle` 之後還在，逐 byte 相同；再跑一次不改任何東西。
- Python 版與 Swift 版的回答與寫出的檔案相同。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/spec-change.py, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/references/working-tree-writers.md, plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh, plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py, plugins/issue-driven-dev/CHANGELOG.md
