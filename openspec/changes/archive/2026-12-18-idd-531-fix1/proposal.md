**GitHub-side tracker**: #531

## Why

PR #799 的審查指出：`--note-label=`（明確給了空值）被當成沒給，靜默用了預設的 `zh`。

## What Changes

- 以「有沒有給這個旗標」判斷，不以「值是不是空字串」判斷：給了空值就是清單外的值，exit 2；用在其他 mode 也 exit 2。

## Non-Goals

- 只修 PR #799 審查指出的這一點，不擴大範圍。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-write-back`: 見 What Changes。

## Impact

- Affected specs: `issue-write-back`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/edit-run/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
