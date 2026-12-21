**GitHub-side tracker**: #552

## Why

PR #853 的審查（三個 Codex 席位）在這個 change 的程式上找到的缺陷，這一輪修正。沒有 remote、GitHub 又沒回預設 branch 時，整段備援被跳過，已合併進本機 `main` 的 `idd/N` branch 被判成 `resume`。

## What Changes

- 沒有 remote 時，預設 branch 改從本機的 `main` 或 `master` 找，不讀 `origin/HEAD`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/check-existing-work.sh`, `plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh`
