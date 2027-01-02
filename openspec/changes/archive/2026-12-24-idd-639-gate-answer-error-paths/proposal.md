**GitHub-side tracker**: #639

## Problem

#623 最後一輪驗證與 #603 第 4 輪留下的幾列，都在 gate 的答案檔與停止模式的紀錄：

- 寫答案檔時，看那個名字的一次失敗會被當成「沒有東西」，或讓警告少說一個還在的連結。
- `append` 關不掉狀態資料夾的 descriptor 時，不讀已經打開的答案。
- `reset` 與 `init` 留下前一個 run 的答案檔；Phase 6 靠模型另外刪。
- gate 的答案有輪次、`next` 的沒有時，照樣寫紀錄；不合的訊息把檔案裡的值原樣印出。
- `summary --json` 原樣輸出 C1 與雙向文字控制字元。

## Root Cause

- `entry_at` 把每一種 `OSError` 都當成不存在；搬移之後第一次看失敗時沒有自己的處理。
- `gate_answer` 直接 `os.close`，沒有用 `close-stage.py` 已有的 `close_dir`。
- 答案檔（#603）比 `reset` 與 `init` 的清理晚加，只有 `--finish` 補上。

## Proposed Solution

- 只有「不存在」算沒有東西；其他錯誤走寫入失敗的那條路。搬移之後看不到時再看一次，照看得到時的做法移除，或說明它為什麼還在。
- `append` 用 `close_dir`；輪次比對把「沒有輪次」算成不合；訊息裡的值以轉義過的 JSON 印出。
- `reset` 與 `init` 在同一把鎖裡刪答案檔。SKILL.md 的 Phase 6 不再要模型另外刪。
- `summary --json` 把印不出來的字元寫成 `\u…`，讀回來的內容相同。

## Non-Goals

- 第 15 列：答案檔要不要只在有停止模式時才寫，待維護者決定。Phase 6 也從它讀等維護者決定的列（#676）。
- 一張 issue 一個答案檔，不是一個 run 一個（#622、#618）。

## Success Criteria

- 看名字的那一次失敗時，gate 的答案與結束碼不變，檢查之前就在的連結不會被換掉。
- `reset`、`init` 之後沒有前一個 run 的答案檔；別的 run 的不動。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `idd-all-rest`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/stop-mode-log.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/stop-mode-log/test.sh, plugins/issue-driven-dev/CHANGELOG.md
