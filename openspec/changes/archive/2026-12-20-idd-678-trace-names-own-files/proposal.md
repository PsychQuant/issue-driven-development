**GitHub-side tracker**: #678

## Why

Spectra 封存時把工作區裡未追蹤、已修改的檔名寫進主規格每一條 requirement 的追溯區塊。工作區不乾淨時，規格裡出現與 change 無關的路徑，其中可能有私人檔名，隨 commit 推上 remote；機械檢查看不出來。

## What Changes

- `archive-settle` 把這個 change 的追溯區塊改寫成只列這張 issue 的 commit 改過的檔案，拿掉的路徑印在 `untraced`。

## Non-Goals

- 不停下來問：拿掉不相干的路徑不會弄丟任何東西。
- 別的 change 寫的追溯區塊不動。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
