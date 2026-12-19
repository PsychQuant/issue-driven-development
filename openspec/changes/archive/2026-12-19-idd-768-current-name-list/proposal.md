**GitHub-side tracker**: #768

## Why

#768 的 `followup-ledger.py pending` 用 repo 名稱搜尋 issue，也已經先取現行名稱，但沒有登記在「會搜尋的步驟」那份封閉清單裡，`repo-current-name` suite 因此失敗。

## What Changes

- 規格、`references/config-protocol.md` 的表與 suite 的清單都加上這一步。行為不變。

## Non-Goals

- 不改其他步驟。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `repo-current-name`: 封閉清單加一項。

## Impact

- Affected specs: `repo-current-name`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/scripts/followup-ledger.py`（docstring）
  - Modified: `plugins/issue-driven-dev/scripts/tests/repo-current-name/test.sh`
