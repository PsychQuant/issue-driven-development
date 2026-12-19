**GitHub-side tracker**: #830

## Why

git 會略過不完整的 `.git` 目錄，成功回報外層的 repo；一個檔裡有兩個 JSON 物件也會通過檢查。兩種都可能用到錯的設定。

## What Changes

- git 回報的最上層與起點之間有 `.git` 時停下。
- 設定檔必須恰好是一個 JSON 物件。

## Non-Goals

(none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-config-lookup`

## Impact

- Affected specs: `idd-config-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/find-idd-config.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/find-idd-config/test.sh`
