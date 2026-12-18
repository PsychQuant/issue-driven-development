**GitHub-side tracker**: #531

## Why

`/idd-edit --correct` 在被更正的段落尾留一行可見文字，標籤固定是中文（`_更正於 …_`）。以英文書寫的 issue 上，這一行開頭是中文、原因句是英文，呼叫端改不了（2026-11-13 在一個公開 repo 的兩張英文 issue 上看到）。

## What Changes

- 新增 `--note-label`，封閉列舉兩個值：`zh`（預設，與現在相同）與 `en`（`_Corrected YYYY-MM-DD: <note>_`）。其他值、或用在 `--correct` 以外的 mode → exit 2。
- 兩種標籤的行都認得：helper 清掉替換文字結尾的舊行時、`idd-close` Step 3.6 讀段落時。已經寫出去的中文標籤不受影響。
- `skills/idd-edit/SKILL.md` 與 `rules/issue-write-back.md`：目標是用英文寫的就帶 `--note-label en`。

## Non-Goals

- issue 的 Clarity Surface 問了「依 issue 的語言自動選，還是在 IDD config 設一次」，沒有人回答。這裡選的是第三種最小的做法：由執行 skill 的 agent 看目標的語言、用旗標帶進來；helper 不猜語言，也不讀 config。日後要加 config，只是替這個旗標給預設值。這個選擇需要維護者確認。
- 只有兩種標籤，不做第三種語言。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-write-back`: 「A corrected section SHALL carry a visible line」加上 `--note-label` 與兩種標籤的辨識。

## Impact

- Affected specs: `issue-write-back`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`、`skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/rules/issue-write-back.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/edit-run/test.sh`、`scripts/tests/issue-write-back/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
