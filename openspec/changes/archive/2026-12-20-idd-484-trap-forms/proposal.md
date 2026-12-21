**GitHub-side tracker**: #484

## Why

關鍵字掃描漏掉粗體的關鍵字與 `www.github.com` 網址；`pr-check` 回 ask 而沒開 PR 時，close stage 的理由只說找不到 PR。

## What Changes

- 掃描認得關鍵字與編號旁的強調符號，以及 `www.` 網址。
- `pr-check --issue` 把回答記進 run-state；`run` 找不到 PR 時把原因寫進理由。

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
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/scripts/lib/ghread.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
