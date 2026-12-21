**GitHub-side tracker**: #650

## Why

讀遠端 tip 到刪除之間沒有鎖，這段時間推上去的 commit 會跟著 branch 被刪。維護者 2026-12-17 決定：帶 lease 的刪除不算要先問人的 `--force`。

## What Changes

- 刪除改用 `git push --force-with-lease=<ref>:<驗證過的 PR head> origin --delete <ref>`。
- 權限表寫明這個例外只限這一種用法。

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
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
