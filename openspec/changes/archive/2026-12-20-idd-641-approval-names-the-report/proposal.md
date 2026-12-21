**GitHub-side tracker**: #641

## Why

報告之後的任何一則 Decision 都被當成同意合併；等 CI 的期間決定被刪、改或收回，也照樣合併。

## What Changes

- 核准要有固定格式的一行，寫出報告、完整的 commit 與合併，並引用人的原話。
- `approval-line` 印出那一行；`idd-comment` 的 decision 加 `--approve-merge`。
- 合併之前再讀一次。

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
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/skills/idd-comment/SKILL.md`, `plugins/issue-driven-dev/references/close-stage-rerun.md`
