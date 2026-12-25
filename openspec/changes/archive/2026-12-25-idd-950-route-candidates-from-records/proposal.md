**GitHub-side tracker**: #950

## Problem

`idd-diagnose` Step 3.7 與 `/idd-route:recommend` 把候選寫死為四個名稱，其中三個是 4.x 的 Claude 模型。`idd-verify` 記錄的是實際的模型，所以 5.x 與 `claude-fable-*` 的紀錄對不上任何候選，推薦退回靜態規則或只看舊模型。

## Root Cause

- 名單是抄在各處的文字，換代時每一處都要改；#251 只處理了 codex 那一側。
- `idd-route` 只把小版號合併成一族，不跨主版號，所以舊名單涵蓋不到新一代。

## Proposed Solution

- 新的 `scripts/route-candidates.py` 從統計檔（repo 的與 global mirror）讀出記錄過的 agent，每一族一個名稱，兩個 skill 都用它。
- 某一側沒有紀錄時以 `codex-xhigh` 或 `claude` 代表，兩個名稱都不含世代。
- README、`CLAUDE.md`、說明與範例不再列模型名單；suite 檢查名單沒有寫回去。

## Non-Goals

- 不改 `idd-route` 執行檔的合併規則與計分。
- 不改寫已有的紀錄，包括連字號寫法的 `claude-opus-5-5`；它以自己的名稱成為候選。
- 不淘汰很久沒用的模型：記錄過的都是候選。

## Success Criteria

- 統計檔裡新出現的模型，不改任何檔案就會出現在 `--candidates`。

## Impact

- Affected specs: `idd-route-candidates`（新）
- Affected code:
  - New: plugins/issue-driven-dev/scripts/route-candidates.py, plugins/issue-driven-dev/scripts/tests/route-candidates/test.sh
  - Modified: plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/references/agent-routing.md, plugins/idd-route/skills/idd-route-recommend/SKILL.md, plugins/idd-route/skills/idd-route-backfill/SKILL.md, plugins/idd-route/skills/idd-route-stats/SKILL.md, plugins/idd-route/README.md, plugins/idd-route/CLAUDE.md, plugins/idd-route/references/static-heuristic.md, docs/commands.md
