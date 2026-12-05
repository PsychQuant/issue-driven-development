## Problem

#644 的 verify 第 2 輪（6 席審查，審到 `1597989`）沒有必須先修的項目，但留下 14 項範圍內待修。維護者決定合併 PR #653 之前先修（#644 的 Decision，2026-12-05）。主要幾項：

- `git push origin --delete` 以非零結束時一律記成保留，沒有再讀遠端；遠端其實已經刪掉時，紀錄是錯的、`restore` 也少了推回那一句。
- 列 open PR 只取 30 筆、沒有檢查是否被截斷；查 PR 排在讀 tip 之後，兩者之間的空窗變長；head 的查詢已經找到 PR、base 的查詢失敗時，原因沒有寫出那個 PR。
- 結果檔不帶 run-state 的 `run_id`，`delete-branch` 分不出兩者是否出自同一次 run。
- 刪除之前不先留紀錄，中斷之後再跑會把刪掉的那一條記成 `absent`；重讀結果檔時沒預期的例外會以 traceback 結束。
- 引數解析區塊呼叫沒有定義的 `abort`，打錯的 `--keep-branches` 不會停下，照預設刪除。
- `Next:` 與幾份文件說刪除之後 clone 一定在預設 branch 上，快轉沒成功或 clone 不在 branch 上時不成立；5c.4 讀結果檔時空檔或不完整的檔被當成「沒有合併」。
- 規格與程式有五處不一致（帳密的處理範圍、`merged_branch` 不合法時的原因、checkout 回非零但已切過去、git 不接受的 branch 名稱、`default_updated` 的意思），文件與範例有幾句過時，四個破壞版測試擋不住。

## Root Cause

第 1 輪的修正讓每一條檢查都在刪除的 process 裡做，但結果的紀錄仍假設刪除指令的結束碼就是遠端的狀態、紀錄寫得進去、兩個檔出自同一次 run；交給人接手的文字假設快轉一定成功。測試的假 gh 不核對傳入的 branch 名稱，幾個 SKILL 區塊的測試由測試框架代為定義 `abort`，所以這些假設沒有被測試擋下。

## Proposed Solution

- push 以非零結束時再讀一次遠端：還在記 `kept`，不在記 `deleted`，讀不到記新的值 `unknown`；`unknown` 與 `deleted` 一樣在 `restore` 列推回那一句，下一次呼叫重新檢查。
- 先查 open PR（head 找到就不再查 base），再讀 tip，再刪；查詢的筆數上限提高，過濾 fork 之前到上限就保留；fork 開的、以這條 branch 為 base 的 PR 也算。
- `run` 寫的結果檔帶 `run_id`；`delete-branch` 在 `run_id` 不同或沒有時保留。
- 刪除每一邊之前先在結果檔記 `deleting`（連同那一邊的還原指令），寫不進去就保留；下一次呼叫看到 `deleting` 而那一邊已經不在時記 `deleted`。重讀結果檔時任何例外都當成寫不回。
- `abort` 定義在 `# >>> arg-parse` 區塊之內，以 64 結束；測試不再替區塊定義它。
- `Next:`、5c.4、`config-protocol.md` 照 `now_on` 與 `default_updated` 寫；`default_updated` 定義成「預設 branch 含有剛 fetch 的 `origin/<default>`」。5c.4 以 `jq -s` 讀結果檔。
- 規格對齊程式：兩條路的原因都不帶帳密（SCP 形式的帳號也拿掉）；`merged_branch` 不合法時原因寫出那個值；checkout 回非零時保留、clone 在哪裡照 `now_on`；branch 名稱另外以 `git check-ref-format --branch` 檢查。
- 文件與範例：SKILL 最後的範例改推 commit；權限表、plugin 的 `CLAUDE.md`、`config-protocol.md` 的用詞；寫明 `merged_branch` 只讀往上找到的第一個設定檔。

## Non-Goals (optional)

- 第 2 輪第 15 到 21 項（範圍外）：#650（lease）、#651（`on: delete` 的 workflow）、#652 與報告。
- SKILL 其他 fence 裡沒有定義的 `abort`：早於 #644，另開 issue。
- Diagnosis 的兩筆 Choice Default Record 與正文 `## Expected` 那一句的讀法：維護者還沒回答，這一輪不動。
- 不重跑六席的 verify（見 #644 的 Decision）。

## Success Criteria

- push 回報失敗而遠端已經刪掉時記 `deleted`，讀不到時記 `unknown`，兩者的 `restore` 都有推回那一句。
- 在查 open PR 時有人推上新的 commit，遠端 branch 保留在新的 commit。
- `--keep-branches` 讓沒有預先定義 `abort` 的區塊以 64 結束。
- 這一輪的每個新行為各有一個破壞版，對應的測試都會失敗。
- `bash plugins/issue-driven-dev/scripts/run-all-tests.sh` 全部通過。

## Impact

- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - Modified: plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh
  - Modified: plugins/issue-driven-dev/references/config-protocol.md
  - Modified: plugins/issue-driven-dev/CLAUDE.md
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
  - Modified: openspec/specs/idd-pr-hitl-modes/spec.md
