**GitHub-side tracker**: #622

## Problem

停止模式的紀錄只在 `next` 回答停下時寫一行，所以有三種 run 不在裡面，或寫不進去：

- 以 fix 結束的 run（安全漏洞中止、自動修正失敗、修到一半被中斷）沒有留下任何紀錄。常常中斷的模式因此看起來比實際好。
- `next` 回答停下之後、`append` 之前，另一個 `/idd-all` 跑了 `init`：它刪掉 gate 的回答檔，這次 run 的結束就寫不進去。
- 被另一個 run 取代的 run 不留紀錄，也就看不出少了幾次。

## Root Cause

- 紀錄沒有記「這次 run 開始了」，報表只有結束的筆數可以當分母。
- `append` 重新讀磁碟上的 run-state，沒有收 `run_id`，只能靠 gate 的回答檔判斷 run 有沒有被換掉。

## Proposed Solution

- `close-stage.py init` 替有停止模式的 run 記一筆 `start`，寫在 `init` 產生的 `run_id` 底下。
- `stop-mode-log.py append` 收 `--run-id`，Phase 4 把 `RUN_ID` 傳給它：fix、結束、被取代各寫一行，只寫在自己的 `run_id` 底下；磁碟上是別的 run 時，用 `next` 的回答與自己的 `start` 寫。
- `summary` 依模式列出開始、乾淨結束、其他結束、沒有結束紀錄（其中被取代的），乾淨結束以全部的開始為分母，並寫出最多可能是幾個；`--hours` 讓各模式用同一段時間比較。

## Non-Goals

- 不改 gate、`next`、修正、停止或合併：紀錄只用來量測。
- 不判斷哪一種模式比較好；那要等真實的 run 累積。
- 不記錄耗時，也不讀 verify 報告。
- 模型遺失 `RUN_ID` 時，`append` 照以前的方式讀磁碟上的 run-state 與 gate 的回答。

## Success Criteria

- issue 留言裡的例子：A 開始 10 次、5 筆結束、3 次乾淨，B 開始 10 次、10 筆結束、5 次乾淨；報表寫出 A 是 3／10（最多 8／10）、B 是 5／10。
- 每一個 Example 有一個在改動之前會失敗的測試。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/stoplog.py
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/stop-mode-log.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/working-tree-writers.md, plugins/issue-driven-dev/scripts/tests/stop-mode-log/test.sh, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/CHANGELOG.md
