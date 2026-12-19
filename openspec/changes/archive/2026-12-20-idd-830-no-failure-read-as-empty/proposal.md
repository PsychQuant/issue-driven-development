**GitHub-side tracker**: #830

## Why

`scripts/find-idd-config.sh` 還有幾處把失敗當成空值：壞掉的 legacy `.md`、缺 `python3`、git 讀 remote 或 superproject 失敗、進不去的 `.claude` 資料夾（審查回報與自己重掃）。

## What Changes

- 這些情況都以結束碼 3 停下；每一個外部指令都分得出「沒有」與「失敗」。
- 沒有 front matter、或 front matter 沒有 `github_repo` 的 `.md`，照舊算沒有寫。

## Non-Goals

(none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-config-lookup`: 結束碼 3 的情況。

## Impact

- Affected specs: `idd-config-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/find-idd-config.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/find-idd-config/test.sh`
