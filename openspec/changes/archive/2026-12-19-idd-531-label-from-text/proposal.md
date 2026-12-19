**GitHub-side tracker**: #531

## Why

`/idd-edit --correct` 在更正的段落尾留一行可見文字，標籤有中英兩種，但沒帶 `--note-label` 時一律寫中文。組 `--correct` 指令的 skill（`idd-verify`、`idd-diagnose`、`idd-reorganize`、`idd-comment` 的 errata）都沒有帶這個旗標，由它們觸發的更正在英文 issue 上仍寫出中文標籤（#804）。

維護者 2026-12-19 的決定：沒有帶旗標時，由 helper 看這次更正的那一段文字自己選；不加 config。

## What Changes

- 沒帶 `--note-label`：替換文字或 `--note` 含漢字寫 `zh`，否則寫 `en`。替換文字裡的 code fence 與行內 code、替換文字結尾那一組舊的可見文字、重複的目標標題、整行的 IDD 標記都不算。
- `--note` 也算，因為它與標籤在同一行：改的內容只有數字或程式碼時，中文的 `--note` 仍配中文標籤。
- 帶了旗標就照旗標；清單外的值與空值照舊 exit 2。
- 四個呼叫端不必改指令；`skills/idd-edit` 與 `rules/issue-write-back.md` 拿掉「英文就自己帶 `--note-label en`」。

## Non-Goals

- 日文標籤。日文漢字與中文同碼，分不出來：有漢字的日文選 `zh`，只有假名的選 `en`，要別的就帶旗標。
- 用 config 設定標籤。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-write-back`: 可見文字的標籤在沒有旗標時怎麼決定。

## Impact

- Affected specs: `issue-write-back`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`
  - Modified: `plugins/issue-driven-dev/rules/issue-write-back.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/edit-run/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
