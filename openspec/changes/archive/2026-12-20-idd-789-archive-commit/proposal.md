**GitHub-side tracker**: #789

## Why

`spectra archive` 除了搬動 change 與更新主規格，還會刪掉 `.gitignore` 裡的 `openspec/.vector-search.db*`，並拿掉主規格檔尾的換行。收尾沒有列出 change 以外的改動，這些會跟著 `chore: archive` 一起 commit。

## What Changes

- `archive-settle` 放回這兩樣（`.gitignore` 只在唯一的差別就是那一行時才放回）。
- 它印 `commit`（屬於這次封存的路徑）與 `outside`（其他有改動的路徑）；契約只 commit 前者、印出後者。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
