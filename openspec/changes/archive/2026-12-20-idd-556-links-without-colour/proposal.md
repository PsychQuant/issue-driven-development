**GitHub-side tracker**: #556

## Why

`links` 直接讀 `git grep` 印出的文字。使用者的顏色設定是 `always` 時，每個標記都回 `missing`；再加上 `color.grep.match=normal` 時，只在 `.md` 或規格目錄底下的標記反而回 `ok`。

## What Changes

- 主 repo 與 submodule 的搜尋都加 `--no-color`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/tests/spec-change-answers/test.sh`
