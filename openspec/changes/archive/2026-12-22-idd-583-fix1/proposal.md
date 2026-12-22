**GitHub-side tracker**: #583

## Why

`idd-583-rest-direct-commit` 之後的自我檢查找到兩處：direct-commit 的 close stage 在本機 CI 閘門跑完之後沒有重讀 Diagnosis 的前提（PR path 有，#673）；規格裡 Phase 5 的兩句沒有寫明只適用於 PR path。

## What Changes

- direct-commit 的 rest issue 在 push 之前重讀一次 Diagnosis 的前提，前提不成立就不 push。
- 規格寫明 `close-stage.py push` 與 PR 只用在 PR path。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
