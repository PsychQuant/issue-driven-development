**GitHub-side tracker**: #857

## Why

PR #869 的審查：commit 訊息第一段有好幾行時，git 的 subject 是折成一行的整段，而 `rest-queue.py` 只看第一個實體行，結尾的 `(#N)` 會漏掉。

## What Changes

- 改讀 git 的 `%s`。

## Non-Goals

- `Refs` 的一行照舊從完整訊息讀。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/rest-queue.py`, `plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
