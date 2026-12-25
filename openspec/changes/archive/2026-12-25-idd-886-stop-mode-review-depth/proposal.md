**GitHub-side tracker**: #886

## Problem

帶 `--review` 的 run 即使同時帶 `--stop exhaustive-all`，也只修 Blocking。「修完 In-scope fix，但由人合併」沒有對應的設定，只能靠對話裡的指示補上。

## Root Cause

- `stopmode.py` 用同一個條件（`review` 或 `in_chain`）決定兩件事：停下時合不合併，以及數哪些列。
- `idd-all` Phase 4 的 `FIX_IN_SCOPE` 只看旗標，不看停止模式。

## Proposed Solution

- 兩件事分開。`--review` 只決定不合併、不結案；有停止模式時，修到哪裡由模式決定。
- 有停止模式的意思照原有的定義：`--stop` 或 config 的 `verify_stop.mode`。
- `next`、停止模式的紀錄與 Phase 4 的迴圈用同一條規則。
- 乾淨的 `--review` run 與雲端 run，PR 正文不因為有停止模式而改變；模式停下時剩下的 finding 列在回報，其中有安全漏洞就不 push。

## Non-Goals

- 沒有停止模式的 `--review` run 不變，兩輪的上限也不變。
- `--in-chain` 不變：每一種模式都只修 Blocking。
- 不新增「停在哪個嚴重度以上」的設定，也不替 `exhaustive-all` 加輪數上限。

## Success Criteria

- `--review --stop exhaustive-all` 在還有 In-scope fix（含 LOW）時 `next` 回 `fix`，修完之後回 `stop`、不合併，close stage 也不合併。
- Phase 4 的迴圈與 `next` 對每一種模式與旗標的組合說法一致。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/stopmode.py, plugins/issue-driven-dev/scripts/stop-mode-log.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/claude-code-remote-tools.md, docs/commands.md, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/scripts/tests/stop-mode-log/test.sh, plugins/issue-driven-dev/CHANGELOG.md
