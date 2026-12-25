**GitHub-side tracker**: #377

## Why

四個 skill 把已發表而寫錯的敘述列在 `### Proposed Corrections` 表裡，無人值守時只列不做，之後沒有任何 skill 讀那張表。錯的原文留在原處，旁邊多一則說它錯的留言。2026-12-17 把 #474 的三點併進來：狀態與結案時列出、結案後套用更正不 reopen、實作者換做法時寫一行。

## What Changes

- 新增 `scripts/open-corrections.py`：從提議之後發生的事讀出每一筆的狀態（已套用、不採用、待處理、不知道）。
- `idd-close` 加 Step 3.7：印出還沒處理的，寫進 closing summary；不問人、不擋結案。
- `rules/issue-write-back.md`：套用已經列出的更正時不 reopen，就地改並補一則說明。
- `idd-implement`：Implementation Complete 加一行「與 Strategy 不同之處」，不改寫 Diagnosis。

## Non-Goals

- 不把狀態寫回那張表：verify 報告貼出後被編輯，verify gate 就不讀。
- `idd-list` 不列出還沒處理的提議。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `in-place-correction`
- `issue-write-back`
- `idd-close-retroactive`

## Impact

- Affected specs: `in-place-correction`, `issue-write-back`, `idd-close-retroactive`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/open-corrections.py, plugins/issue-driven-dev/scripts/tests/open-corrections/test.sh
  - Modified: plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/rules/issue-write-back.md, plugins/issue-driven-dev/scripts/tests/issue-write-back/test.sh, plugins/issue-driven-dev/scripts/tests/close-retroactive-table/test.sh, plugins/issue-driven-dev/CHANGELOG.md
