**GitHub-side tracker**: #800

## Why

`/idd-edit --correct` 的檢查漏掉三種少見寫法：更正把結尾標籤在下一段的 `<details open>` 改成 `<details>`，下面的內容就預設收合；屬性值裡有 `<` 或 `>` 時標籤認錯；兩段文字相同的引文有一段本來就折疊時，另一段被折起來不會被發現。

## What Changes

- 比對更正段落之後還開著的 `<details>` 時，連同每一個預設是否展開一起比。
- 標籤照 HTML 讀：引號裡的屬性值可以有 `<` 與 `>`，值裡的 `<s>` 不是標籤。
- 折疊裡的引文比出現次數，不只看文字在不在。

## Non-Goals

- 引號不成對的標籤照舊當成標籤。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `in-place-correction`: 新增一條 requirement。

## Impact

- Affected specs: `in-place-correction`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
