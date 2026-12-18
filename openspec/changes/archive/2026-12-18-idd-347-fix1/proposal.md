**GitHub-side tracker**: #347

## Why

PR #799 的審查指出：`_issue_append` 插入新段落時把 Current Status 上方（或檔尾）的空白行丟掉了，原有內容因此不是逐位元組不變。

## What Changes

- 插入點改在那些空白行之後：新正文是舊正文在一個位置放進新段落，任何一行都不丟。上一行不是空白時才補一行空白。

## Non-Goals

- 只修 PR #799 審查指出的這一點，不擴大範圍。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `append-vs-modify-discipline`: 見 What Changes。

## Impact

- Affected specs: `append-vs-modify-discipline`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/edit-run/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
