**GitHub-side tracker**: #409

## Why

`/idd-edit --correct` 的兩道檢查都以 Markdown 的解析結果判斷「更正範圍以外沒有改變」。`<details>` 不改變後面各行的解析結果，卻改變呈現：沒關的 `<details>` 會把它後面的內容（包括 `## Current Status`）收進預設收合的摺疊區；一對 `<details>…</details>` 包住原樣保留的 `Original text` 引文，逐字比對照樣通過，引文卻被收合。issue 沒有另外的決定留言，做法照 Diagnosis 建議的 (a)：本機 parser 的 `<details>` 深度不變量。

## What Changes

- helper 從 parser 的 HTML token（`html_block`、`html_inline`）讀出 `<details>` 的開與關，算出每一行開頭有幾個 `<details>` 還開著。code span、code block、HTML 註解裡的不算；名稱比對不分大小寫，`<detailsx>` 不是 `<details>`。
- `compose-correction`（`--section`）：被取代區段之後的每一行，以及正文結尾，開著的 `<details>` 數目在更正前後必須相同，否則 exit 6（prepare 記為 `REASON=unclosed-block`）。
- `check-correction` 第 (6) 條：verbatim block 有一行開頭位在開著的 `<details>` 裡、而原文沒有，視同藏起來，exit 6。原文本來就把引文放在 `<details>` 裡的，照樣保留可以通過。
- `skills/idd-edit/SKILL.md` 的閘門表補上 `<details>`。

## Non-Goals

- 不呼叫 GitHub 的 render API 比對 HTML（要多一次網路呼叫、要 fail closed、仍要另做 DOM 分析）。
- `--scope whole-comment` 不檢查沒關的 `<details>`：整則 comment 之後沒有其他內容。引文被收合的檢查兩種範圍都做。
- 其他沒關的行內格式標籤（`<s>`、`<b>` 等）是 #441。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `in-place-correction`: 新增一條 requirement，規定更正不得改變 `<details>` 收合的範圍，也不得把 verbatim block 收進 `<details>`。

## Impact

- Affected specs: `in-place-correction`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
