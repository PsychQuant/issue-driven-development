**GitHub-side tracker**: #347

## Why

`/idd-edit` 的目標只有 comment；`issue:<N>`（issue 正文）只給 `--correct` 用。要在正文補一段時沒有入口，人會回頭用裸 `gh issue edit`，沒有備份、預覽與標記（#345 的正文覆蓋事故）。維護者 2026-12-17 的決定有兩件小事。

## What Changes

- 第一件（回答釐清問題不經 idd-edit）：`/idd-clarify #N --status resolved=<列號>,<原因>` 在 main 上已經把原因寫進該列的 Status 欄，不需要改程式；`skills/idd-edit/SKILL.md` 補一句指向它。
- 第二件：`issue:<N>` 開放 `--append`。附加的文字插在 `## Current Status` 區塊之前（連同它正上方的 `---`），正文沒有 `## Current Status` 時加在結尾；自成一節 `## Edit YYYY-MM-DD`，標記帶 `target="issue-body"`。原有內容逐位元組不變。
- 拒絕（`REASON=protected`）五種：內文帶 `## Current Status` 或 `### Clarity Surface` 開頭的行、內文含 HTML、加上去之後下方各行的解析結果會變、正文有不只一個 `## Current Status`、正文有單獨的 CR。
- 備份檔名 `issue-<N>-body-<unix time>.md`；寫入走 gh-egress 的 `edit`。

## Non-Goals

- `--replace` 與 `--prepend-note` 對正文不做（決定留言）。
- 不帶 `issue:` 的 `#N` 仍指 comment，不改預設。
- 自成一節的標題是實作時加的：決定只說「插在 `## Current Status` 之前」，但那個位置常緊接在 `### Clarity Surface` 表格之後，沒有標題的話補的文字會落在 idd-clarify 的區塊裡。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `append-vs-modify-discipline`: 新增一條 requirement，規定 `--append` 對 issue 正文的位置、形狀與拒絕條件。

## Impact

- Affected specs: `append-vs-modify-discipline`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/edit-run/test.sh`、`scripts/tests/in-place-correction/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
