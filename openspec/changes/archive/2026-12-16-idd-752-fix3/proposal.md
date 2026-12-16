**GitHub-side tracker**: #752

## Problem

第 3 次跨模型審查指出：commit 裡看不到內容的檔，文字叫人打開現在的檔看，而先前版本仍會被推出去；Git LFS 的指標不會被當成看不到內容。

## Root Cause

「看過內容」沒有寫明是哪一個版本。

## Proposed Solution

- 寫明看的是那個 commit 裡的版本；LFS 指標與二進位檔、submodule 同樣處理。
- 規格的條件表補上 commit 有疑慮時擋哪幾步。

## Non-Goals

- 不自動解讀二進位檔。

## Success Criteria

- suite idd-online-doc 通過。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-online`: 看不到內容的檔怎麼處理。

## Impact

- Affected specs: idd-online
- Affected code:
  - Modified: docs/idd-online/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
