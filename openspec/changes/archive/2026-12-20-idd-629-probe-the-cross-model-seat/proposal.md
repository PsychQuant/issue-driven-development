**GitHub-side tracker**: #629

## Why

Codex 額度用完時，每一輪 verify 都少一席、保證不會自動合併，而使用者要等整輪跑完才知道。

## What Changes

- `verify-round.py probe` 在派出 reviewer 之前送一次極短的請求，分可用、額度用完、分不清。
- 額度用完時 attended 先問；`idd-verify` 在無人值守又沒帶 `--accept-no-cross-model` 時停在派出之前；`/idd-all` 無人值守時自己帶這個旗標，走到開 PR、絕不自動合併。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 見 spec delta。
- `idd-pr-hitl-modes`: 見 spec delta。

## Impact

- Affected specs: `idd-verify`, `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/codexprobe.py`
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/scripts/rest-queue.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/verify-round.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
