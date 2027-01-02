**GitHub-side tracker**: #622

## Problem

#622 的 verify 第 1 輪找到 13 件事。最重要的一件：`next` 回答 fix 之後紀錄寫不進去時，Phase 4 的區塊沒有說不要重跑。重跑會再問一次 `next`，這次的回答是停下，run 就停了，問題沒有修。其餘的只影響量測、測試與文字：

- 兩條 requirement 說同一件事而內容不同（`replaced` 那一行有什麼、沒有停止模式的 run 會不會出聲），有些 Example 沒有說它們只在不帶 `--run-id` 時成立。
- `append` 拿別張 issue 的 id 呼叫時，會寫到那張 issue 底下，沒有訊息。
- `append` 讀紀錄時沒有寫入時的防護：FIFO 會卡住，符號連結照樣讀過去，巢狀很深的一行讓那次結束記不下來。
- 有 `fix` 而沒有 `start` 的 run，它的 to-fix 數不會出現在報表。
- 文件沒有說「乾淨結束」包含哪些情況、哪些 run 會一直留在「最多」裡；run-state 只是不見了的 run 被寫成被另一個 run 取代。
- 三條 `summary` 的規則沒有測試。

## Root Cause

- fix 的回答從 #622 起才寫紀錄，所以「寫不進去」是新的情況；區塊的註解只寫了 gate 的回答檔不能用的時候。
- 新的 requirement 加進來時，舊的那一條只改了一部分。
- `append` 從 #622 起才讀紀錄檔，用的是 `summary` 原本的讀法。

## Proposed Solution

- 區塊的註解涵蓋每一種沒有寫成的紀錄，警告那一行也說不要重跑這個區塊。
- 一行紀錄帶什麼、哪個回答寫哪一行，各只由一條 requirement 說；舊的 Example 寫明不帶 `--run-id`。
- 找到的 `start` 屬於別的 repo 或 issue 時，`append` 說出來，不寫。
- `append` 與 `summary` 用同一個讀法：只讀一般檔案，不跟隨符號連結，不等待。讀不到時兩者都說出來，以 1 結束。
- 沒有 `start` 也沒有結束的 run，報表印出它到目前為止的 to-fix 數。
- 規格與文件寫明「乾淨結束」與「最多」的意思；報表寫「被取代，或 run-state 已經不在」。

## Non-Goals

- 不改「乾淨結束」與「最多」的算法，只寫清楚。這是我們的選擇，因為之後要改算法時最容易收回。
- 不改 gate、`next`、修正、停止或合併。
- 不判斷 id 是不是同一張 issue 較早的 run 的：那種抄錯仍然寫在給的 id 底下。

## Success Criteria

- `next` 回答 fix 而紀錄寫不進去時，區塊印出的警告說不要重跑，`NEXT_JSON` 不變。
- 每一個新增或改過的 Example 有測試。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/stop-mode-log.py, plugins/issue-driven-dev/scripts/lib/stoplog.py, plugins/issue-driven-dev/scripts/close-stage.py (a message), plugins/issue-driven-dev/scripts/rest-queue.py (a comment), plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/stop-mode-log/test.sh
