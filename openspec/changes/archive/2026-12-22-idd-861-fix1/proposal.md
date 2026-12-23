**GitHub-side tracker**: #861

## Why

PR #869 的審查找到兩處：程式 repo 的 open 清單讀不到時，已合併的清單也不讀，會漏掉該擋的 PR；issue 建立之前就合併的 PR 留下的 branch 被當成可以接續。

## What Changes

- 兩份清單分開讀，一份失敗不影響另一份的證據。
- 「已 merge 的殘留」用讀到的每一張已合併 PR 的 head 判斷，不受 issue 的建立時間限制。

## Non-Goals

- 比讀到的頁數更早的 PR 留下的 branch 仍認不出來，與 issue repo 的清單相同。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/check-existing-work.sh`, `plugins/issue-driven-dev/scripts/lib/issueprs.py`, `plugins/issue-driven-dev/references/pr-issue-matching.md`, `plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
