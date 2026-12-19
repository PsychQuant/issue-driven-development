**GitHub-side tracker**: #636

## Why

PR #829 的審查：superproject 的設定只寫 `"submodules": "off"`、沒有寫 `github_repo` 時，這個 opt-out 沒有作用，submodule 裡跑的 script 讀了 submodule 自己的 `origin`。

## What Changes

- opt-out 看設定檔的 `submodules`，不再以「同一個檔有寫 `github_repo`」為前提。
- 設定沒有 `github_repo` 時用 superproject 的 `origin`；那裡也讀不出 repo 時 exit 2，不退回 submodule 的 `origin`。

## Non-Goals

- 不改 skill 內嵌的 `find_idd_config`（另有 follow-up）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-attachments`: 「The target repository of process-attachments.sh is read from the repository it runs in」的文字與 Example。

## Impact

- Affected specs: `issue-attachments`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/process-attachments.sh`
  - Modified: `plugins/issue-driven-dev/rules/process-attachments.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
