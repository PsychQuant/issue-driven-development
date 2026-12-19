**GitHub-side tracker**: #589

## Why

比對改到的檔用 `git diff`，clone 設了 `diff.ignoreSubmodules` 時會漏掉 submodule 指標的改動，別張 issue 的 commit 因此被當成沒帶進東西。

## What Changes

- 改比兩個 commit 的 tree，明確包含 submodule；動到 CI 的檢查也用同一個比對。

## Non-Goals

- (none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
