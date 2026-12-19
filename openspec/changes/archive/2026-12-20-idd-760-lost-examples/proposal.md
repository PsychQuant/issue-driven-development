**GitHub-side tracker**: #760

## Why

delta 抄漏一個 Example、封存之後，測試還帶著它的標記也照樣通過，`links` 只查「Example 有沒有標記」，不查反方向，所以回 `ok`。

## What Changes

- `links`：base 的規格有、head 的規格沒有的 Example，還有檔案帶著它的標記時列進 `missing`，寫出檔案。
- 範圍以外、早就沒有 Example 的標記不列：在這個範圍之前就是那樣，分不出是遺漏還是測試裡的示範文字。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/tests/spec-change-answers/test.sh`
