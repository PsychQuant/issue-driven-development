**GitHub-side tracker**: #964

## Problem

#964 的 verify 第 1 輪找到三列 MEDIUM 與十五列 LOW、INFO：

- 規格寫了 bash 3.2，測試在 PR 的檢查裡沒有跑 3.2，也沒有說。
- 使用者同意寫入之前，看不到回填的紀錄分數都是最高分，也看不到被當成 verify report 的不一定是 verify report。
- `actionability-gate` 新加的兩列 Example 沒有測試看住。
- 規格對沒填的值說法不一致，形狀檢查太鬆，被拒絕的值原樣印出，Step 3.7 叫人更正本來就對的值。

## Root Cause

- suite 取 `bash` 與 `/bin/bash`，在 Linux 是同一個；`bash32` job 的清單沒有它。
- 說明只寫了 v0.3.0 讀哪些欄位，沒有寫它怎麼挑留言，也沒有寫推薦引擎拿到這些值會算出什麼。
- 規格把「沒填就不呼叫」寫成通則，又讓兩個值退回預設。

## Proposed Solution

- suite 少了哪一種 shell 就印一行。把它加進 PR 的 `bash32` job 要改 CI 的 workflow，留到 #965 一起給維護者看過再加。
- 回填在問使用者之前說明紀錄的分數、怎麼挑留言、不查作者；問句寫出 repo 與統計檔。
- 規格點名兩個可以不填的值與適用的三個區塊；程式只認原本的 placeholder，只收完整路徑，`realpath` 失敗就停，訊息只寫值的名稱。
- Step 3.7 寫明每一種最後一行要不要加 `### Recommended Agent`。

## Non-Goals

- 不改 `PsychQuant/idd-route-swift`；留言超過 64 KB 不會結束的缺陷要在那個 repo 修。
- 不改 `/idd-route:recommend` 的區塊。
- 不在 `self-contained-blocks.md` 的清單加種類，也不處理關閉 routing 的設定沒有程式讀的問題。

## Success Criteria

- 報告的 18 列 In-scope fix 各有修正，寫得出檢查的各有一項在修正之前失敗的檢查。

## Impact

- Affected specs: `idd-route-calls`
- Affected code:
  - Modified: plugins/idd-route/skills/idd-route-backfill/SKILL.md, plugins/idd-route/skills/idd-route-stats/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/references/agent-routing.md, docs/commands.md, plugins/issue-driven-dev/scripts/tests/idd-route-blocks/test.sh, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/CHANGELOG.md, plugins/idd-route/CHANGELOG.md
