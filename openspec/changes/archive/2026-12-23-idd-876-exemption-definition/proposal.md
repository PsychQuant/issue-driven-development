**GitHub-side tracker**: #876

## Why

issue 宣告 `no behaviour change` 時，reviewer 的審查規則只有「任何行為改動都是 HIGH」，沒有說行為指什麼，也沒有列出四種豁免。單次回覆的 reviewer 打不開契約，只改測試的 issue 因此被判成 HIGH。

## What Changes

- 審查規則逐字引用 `references/spec-wrapper.md` 第 2 步的定義與四種豁免，執行時讀出來，不另外維護一份。
- 說明只改測試或 CI 設定時照測試審。
- 引用不到時 `rules` 以 2 結束，不寫規則檔。

## Non-Goals

(none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/reviewrules.py`, `plugins/issue-driven-dev/scripts/verify-round.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
