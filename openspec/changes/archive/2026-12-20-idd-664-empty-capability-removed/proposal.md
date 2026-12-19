**GitHub-side tracker**: #664

## Why

change 移除一個 capability 的全部 requirement 時，`spectra archive` 留下只有 Purpose 的主規格檔；契約沒有說怎麼辦，規格搜尋之後還會看到已經廢止的名稱。

## What Changes

- `archive-settle` 在主規格因這個 change 而沒有任何 requirement 時刪掉那個檔（目錄空了就一起刪），印在 `removed`；刪除與封存放進同一個 commit。

## Non-Goals

- 不動這個 change 沒有移除 requirement 的 capability，即使它本來就是空的。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
