**GitHub-side tracker**: #964

## Problem

#964 的 verify 第 3 輪有四列要在這張 issue 裡處理。這個 change 處理其中兩列：

- 回填的 skill 原本預先核准整個 `gh`，現在只核准 `gh issue list`。規格沒有寫這件事，測試也看不出清單被放寬回去。
- `/idd-route:stats` 說 1.0 代表一次就過、Merge% 是最後合併的比例。回填的紀錄輪數一律是 1、outcome 一律是 `merged`，這兩句對它們不成立。回填的 skill 又叫人用這張表確認紀錄是否合理，而這張表看不出來。

另外兩列沒有改到 requirement，不在這個 change 裡：替既有的五句話補檢查，以及 README 與 CHANGELOG 描述 `bash32` 清單的文字。

## Root Cause

- 第 2 輪的修正改了 `allowed-tools`，只寫進 CHANGELOG 與測試，沒有寫進規格。
- 回填以前寫不進任何紀錄，所以沒有人看出統計的說明不適用於它們。

## Proposed Solution

- requirement「A backfill shows its counts before it writes」加兩段：哪一個 `gh` 指令預先核准，以及回填的紀錄裡哪些是固定值、兩個 skill 各要說什麼。
- 測試比對整份 Bash 的清單，不是只找有沒有那一行。
- `/idd-route:stats` 的〈解讀〉加一點；回填的 skill 改掉那一句。

## Non-Goals

- 不改 `PsychQuant/idd-route-swift`：執行檔仍然寫固定值，也不在表裡標出回填的紀錄。

## Success Criteria

- 清單加回 `Bash(gh:*)` 時測試失敗。
- 兩個 skill 各有一項在修正之前失敗的檢查。

## Impact

- Affected specs: `idd-route-calls`
- Affected code:
  - Modified: plugins/idd-route/skills/idd-route-backfill/SKILL.md, plugins/idd-route/skills/idd-route-stats/SKILL.md, plugins/issue-driven-dev/scripts/tests/idd-route-blocks/test.sh, docs/commands.md, plugins/idd-route/CHANGELOG.md
