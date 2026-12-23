**GitHub-side tracker**: #857

## Why

一條 branch 涵蓋好幾張 issue 時，只有名稱裡的第一個號碼會被認出來，其餘的 rest 會從預設 branch 再做一次。

## What Changes

- `next` 交出之前也看本機 `idd/` branch 上、預設 branch 沒有的 commit：subject 以 `(#N)` 結尾，或有以 `Refs` 開頭並帶 `#N` 的一行。
- `start` 把這些 issue 與所在的 branch 列在 existing work 那一行。

## Non-Goals

- 只看 `idd/` 底下的本機 branch；遠端的由 `check-existing-work.sh` 看。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/rest-queue.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
