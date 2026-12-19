**GitHub-side tracker**: #766

## Why

`followup-ledger.py apply` 把 follow-up 的標題寫進對照表的表格時不處理 `<`。標題含 `<!--` 時，GitHub 把那一格之後的內容當成 HTML 註解：表格的後半與稽核行在頁面上看不到。第一行的資料不受影響（JSON 裡 `<` 寫成跳脫），受影響的是給人看的表格；只看頁面的人會以為那些列不存在。談 HTML 或模板的發現，標題很容易帶 `<!--`。規格目前沒有規定表格的格子怎麼處理 `<`。

## What Changes

- 表格的 `Finding` 欄、`Note` 欄與稽核行裡，`<` 寫成全形的 `＜`。第一行以下整則留言不含 `<`。
- 第一行的 JSON 不變，`read` 讀回的標題與原因與寫入時相同。

## Non-Goals

- 不用 `&lt;`：code span 裡的 `&lt;` 在 GitHub 上照字面顯示，而提到 tag 的標題通常寫在 code span 裡。全形字元在 code span 內外都一樣，做法與既有的 `@` → `＠` 相同。
- 沒有在 GitHub 上實際貼一則留言看呈現（那是寫入）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `verify-followup-ledger`: 第一條 requirement 補上 `<` 的寫法與一個 Example。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/followup-ledger.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
