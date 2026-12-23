**GitHub-side tracker**: #858

## Why

#345 讓 `gh-egress.sh edit` 在覆寫 issue 正文之前檢查標題還在。`edit-comment` 也是整則覆寫，卻沒有同樣的檢查：讀到的內容若遺失，整則 Diagnosis 會被 audit 區塊蓋掉。

## What Changes

- `edit-comment` 寫入前讀回現有留言；任何標題不在新內容裡就以 18 拒絕，讀不到就不寫。
- `--allow-heading-loss` 也用在 `edit-comment`；`/idd-edit` 的 `--replace` 與 `--correct` 改寫 comment 時帶它。

## Non-Goals

- 只比對標題，不比對內文。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/heading_keep.py`, `plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py`, `plugins/issue-driven-dev/scripts/gh-egress.sh`, `plugins/issue-driven-dev/scripts/idd-edit-helper.py`, `plugins/issue-driven-dev/references/claude-code-remote-tools.md`, `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
