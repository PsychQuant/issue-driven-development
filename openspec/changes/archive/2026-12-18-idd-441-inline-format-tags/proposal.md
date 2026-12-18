**GitHub-side tracker**: #441

## Why

沒關的行內格式標籤會在後面每一個區塊被重新開啟（HTML 的 active formatting elements）。維護者 2026-12-17 以 GitHub 的 markdown 渲染 API 實測：「foo `<s>`bar」之後的 `## Current Status` 與清單全部被包進 `<s>`。agent 自己寫更正時漏關一個標籤，就會改變整張 issue 的呈現；`compose-correction` 的檢查只看解析結果，看不到這件事。

## What Changes

- `compose-correction` 拒絕（exit 6，prepare 記為 `REASON=unclosed-block`）替換內容裡開關不成對的行內格式標籤。封閉列舉 14 個：`s`、`strike`、`b`、`i`、`u`、`em`、`strong`、`code`、`tt`、`small`、`big`、`font`、`nobr`、`a`。不成對指：開的比關的多，或遇到關的時候同名的沒有開著。
- 與 #409 的 `<details>` 共用同一個掃描（parser 的 HTML token；code、HTML 註解、autolink 裡的不算；名稱不分大小寫、要有邊界，`<br>` 不是 `<b>`）。
- 訊息列出不成對的標籤名稱。`skills/idd-edit/SKILL.md` 的閘門表列出這 14 個。

## Non-Goals

- 只檢查替換內容本身；原文其他地方本來就不成對的標籤不管。
- 不檢查交錯的巢狀（`<b><i></b></i>`）：每個名稱各自成對即可。
- `--append`、`--replace`、`--prepend-note` 不加這個檢查（決定留言只指 compose-correction）。
- 維護者的決定說與 #409 在同一個變更裡做；這批的規矩是一張 issue 一個 change，所以分成相鄰的兩個 change，掃描在 #409 引入、這裡擴充清單。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `in-place-correction`: 新增一條 requirement，規定替換內容的行內格式標籤必須成對。

## Impact

- Affected specs: `in-place-correction`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh`、`scripts/tests/edit-run/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
