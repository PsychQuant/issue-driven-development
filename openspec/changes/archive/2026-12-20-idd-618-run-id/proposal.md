**GitHub-side tracker**: #618

## Why

gate 把磁碟上當下的紀錄當成自己的 run。另一個 `/idd-all` 在兩輪之間換掉紀錄時，這個 run 的下一次 gate 會把自己的報告記成新 run 的一輪。

## What Changes

- `init` 印出 `run_id`；`gate` 與 `next` 收 `--run-id`，紀錄是別的 run 的、或不見了，就回 `replaced`，不讀也不寫。
- Phase 4 把 Step 0.7 印出的 `run_id` 帶進每一次呼叫。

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
