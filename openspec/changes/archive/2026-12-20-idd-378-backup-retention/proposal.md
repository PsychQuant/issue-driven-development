**GitHub-side tracker**: #378

## Why

`/idd-edit` 的備份留著被取代的舊內容，從不清掉，AI 也讀得到。

## What Changes

- 備份保留 7 天；之後每次執行 `/idd-edit`（不論哪種模式）都先刪掉更舊的。天數寫死（維護者 2026-12-17 的決定）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `in-place-correction`: 新增一條 requirement。

## Impact

- Affected specs: `in-place-correction`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/edit-run/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
