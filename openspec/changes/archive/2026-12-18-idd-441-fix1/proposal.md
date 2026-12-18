**GitHub-side tracker**: #441

## Why

PR #799 的審查指出：`_Blocks` 遇到沒有 `map` 的 token 就整個跳過，連它的 children 一起；表格儲存格的 inline token 若沒有 `map`，裡面的行內 HTML 就不會被 #409、#441 與 #347 的檢查看到。釘住的 markdown-it-py 4.0.0 會給儲存格行號，所以目前實際上擋得到；這個修正讓它不依賴這一點。

## What Changes

- `_Blocks` 對沒有行號的 inline token 照樣掃 children，行號用前一個有行號的 token（所在列）。
- 測試：表格儲存格裡沒關的 `<s>`、`<details>` 被拒；把儲存格 token 的行號拿掉後仍找得到標籤（這一項在舊寫法下失敗）；`--append` 到正文時表格裡的行內 HTML 被拒。

## Non-Goals

- 只修 PR #799 審查指出的這一點，不擴大範圍。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `in-place-correction`: 見 What Changes。

## Impact

- Affected specs: `in-place-correction`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh`、`scripts/tests/edit-run/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
