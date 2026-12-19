**GitHub-side tracker**: #777

## Why

PR #829 的審查：同一份報告裡，一個已經記在 `seen` 的 key（那一筆發現對到既有的列）之後再用在 `new`，`apply` 會接受並多出一列，同一筆發現就有兩列。反方向（`new` 的 key 再用在 `keys`）本來就會拒絕。

## What Changes

- `apply` 拒絕 `new` 裡已經在該輪 `seen` 的 key。

## Non-Goals

- 別的報告用同一個 key 是另一筆發現，照舊接受。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `verify-followup-ledger`: 「A round is identified by its verify report」的文字與 Example。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/followup-ledger.py`
  - Modified: `plugins/issue-driven-dev/references/followup-ledger.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
