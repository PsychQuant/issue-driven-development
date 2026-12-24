**GitHub-side tracker**: #620

## Problem

#602 驗證留下的幾列：

- Phase 6 的清理不認 run。被另一個 `/idd-all` 取代的 run 印完回報之後，會刪掉取代者的 run-state 與 unattended 標記，取代者就停在 verified。
- 幾處「拿到鎖之後再看一次」沒有測試；兩個等鎖的測試看秒數，負載高時會誤判。
- `init` 寫不進 run-state 時以 3 結束，規格沒有寫；連 state 資料夾都建不了時仍是 traceback 與 1。Phase 4 有一段文字的括號放錯位置。

## Root Cause

- `reset --run-id`（#634）加入時只用在 verify 停在探測的那條路，Phase 6 仍是不帶 `run_id` 的 `reset`，再加一次無條件的 `clear_unattended`。

## Proposed Solution

- `reset` 可以同時給 `--finish yes` 與 `--keep-stopped yes`。Phase 6 改成一個指令，帶 Step 0.7 印出的 `run_id`：紀錄是別的 run 的就以 4 結束、什麼都不刪。meeting run 用同一個指令；還沒跑到 Step 0.7 的 run 沒有紀錄，只清自己寫的標記。
- 等鎖的測試由另一個程序拿著鎖，等到被測的程式要鎖了才放，看的是先後順序。同一個工具也用來測「比對要在拿到鎖之後做」。
- `init` 建不了 state 資料夾時也以 3 結束，並說明原因。
- 補上紀錄被刪掉、有停止模式時漏記一輪的測試。

## Non-Goals

- 少記一輪就不自動合併（第 7、8 列）：照舊，輪數上限無法證明有守住時，停在安全的一邊。
- issue 的鎖不設時限（第 13 列）：照舊，拿著鎖的人只讀寫本機的檔，程序結束鎖就放掉。
- 第 9 列已經由 #564 做掉。
- 有紀錄的 run 在 abort 時的清理不變。

## Success Criteria

- 被取代的 run 在 Phase 6 之後，取代者的紀錄、gate 的答案檔與標記都在。
- 拿掉鎖、把比對移到鎖外、或拿掉任一處重看，都有測試失敗。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/close-stage/lock_holder.py
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/unattended-contract.md, plugins/issue-driven-dev/references/working-tree-writers.md, plugins/issue-driven-dev/references/close-stage-rerun.md, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/CHANGELOG.md
