**GitHub-side tracker**: #601

## Why

PR #809 的審查對 Step 4.5 指出兩件事：

1. 沒有呼叫端給的 PR 號時，區塊靠 Step 1.5 留下的 `$EW_JSON`；shell 變數不跨 Bash 呼叫，而且到這一步 issue 已經關了，helper 不再回報那種證據。單獨執行時它等於沒有 PR 的資訊，已合併的 PR 可能被記成 `abandoned`。
2. 沒有 PR 的那一支把「`git log` 沒印出 hash」當成「沒有 commit」。`git log` 失敗，或 clone 是 shallow 時，那只表示沒搜到。

## What Changes

- 區塊自己查已合併的 PR：清單讀到 1000 筆，內文在 code fence 之外有宣告行（`Refs`／`Closes`／`Fixes`／`Resolves`）帶精確的 `#N` 才算。
- `abandoned` 只在兩件事都成立時才寫：PR 的查詢成功而且沒有宣告的 PR；`git log` 成功而且 clone 不是 shallow。否則不寫 outcome、印一行原因。看得到的 commit 仍然算 `merged`。

## Non-Goals

- 不用檔案把 `$EW_JSON` 帶過去：到 Step 4.5 再查一次比較不會讀到過期的內容。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-routing-outcome`: 新增一條 requirement。

## Impact

- Affected specs: `idd-close-routing-outcome`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`、`plugins/issue-driven-dev/references/agent-routing.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh`
