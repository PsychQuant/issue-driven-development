**GitHub-side tracker**: #964

## Problem

#964 的 verify 第 2 輪通過，還有八列 LOW 與 INFO 要在這張 issue 裡處理。這個 change 處理其中七列：

- 回填的 skill 叫 session 跑 `gh`，`allowed-tools` 卻沒有 `gh`，也沒有說會詢問。
- 使用者同意寫入之前，看不到兩件事：滿 5 筆之後推薦不再看 global 的紀錄；codex 的回填紀錄不影響推薦。
- 沒有說執行檔以錯誤結束時怎麼辦。寫入可能已完成一部分，找不到 `gh` 時也會印 0 筆。
- 規格有一列寫得比程式寬：以 tier 開頭的 Complexity 後面有別的字時，照樣會呼叫執行檔。
- `actionability.sh` 讀不到時，Step 3.7 說是 Complexity 沒有 tier。
- `/idd-route:stats` 沒有說表裡的名稱是資料。

第八列是 PR 的 bash 3.2 檢查沒有跑 `idd-route-blocks`。那一行改 CI 的 workflow，等 #1041 合併之後在這個 branch 加上，不在這個 change 裡。

## Root Cause

- 第 1 輪的修正加了 `gh` 的步驟，沒有一起看 `allowed-tools`。
- 說明只寫了分數怎麼算，沒有寫推薦從哪一份紀錄開始讀、候選收哪些名稱。
- Step 3.7 把「共用的程式讀不到」與「沒有 tier」收在同一個分支。

## Proposed Solution

- `allowed-tools` 加 `Bash(gh issue list:*)`；`gh api` 也能寫入，不預先核准，在那一步寫明。
- 回填的兩步說明補上那兩件事，加一條錯誤結束時的做法。
- 規格那一列改成「形狀不對、而且含那段文字的值」。
- Step 3.7 在 `actionability.sh` 讀不到時印另一句，並寫明這時不改 Complexity。
- `/idd-route:stats` 的鐵律加一條。

## Non-Goals

- 不改 `PsychQuant/idd-route-swift`。
- 不處理報告裡的兩列 Follow-up：沒有程式讀的 `config.json`，以及 repo 大小寫不同時的重複紀錄。

## Success Criteria

- 七列各有修正；除了只改規格用字的那一列，各有一項在修正之前失敗的檢查。

## Impact

- Affected specs: `idd-route-calls`
- Affected code:
  - Modified: plugins/idd-route/skills/idd-route-backfill/SKILL.md, plugins/idd-route/skills/idd-route-stats/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/scripts/tests/idd-route-blocks/test.sh, plugins/issue-driven-dev/CHANGELOG.md, plugins/idd-route/CHANGELOG.md
