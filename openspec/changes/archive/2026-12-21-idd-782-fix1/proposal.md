**GitHub-side tracker**: #782

## Why

verify 第 1 輪：GitHub 沒有渲染報告時，位置檢查與輪次一節都被跳過；已刪除的檔案也被當成受審 commit 上的位置。

## What Changes

- `check` 在 GitHub 沒有渲染時，用報告原文的列照樣檢查位置、寫出輪次一節。
- 位置的檔案必須在受審的 commit 上；缺了檔案寫 `none`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 見 spec delta。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/scripts/lib/verifyhistory.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
