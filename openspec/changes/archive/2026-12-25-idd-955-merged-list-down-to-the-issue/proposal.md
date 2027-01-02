**GitHub-side tracker**: #955

## Problem

`check-existing-work.sh` 只讀最近 100 筆已合併的 PR。比那 100 筆更早開的 issue 一律是 `unknown`，`/idd-all rest` 因此永遠不交出它們；合併的 PR 越多，這種 issue 越多。

## Root Cause

- 讀多少筆是固定的，而且在讀要查的 issue 之前就讀完，所以不知道該讀到哪一天。
- 清單依建立時間由新到舊的界線（#471）只用來免除比較新的 issue，沒有用來決定要不要再讀一頁。

## Proposed Solution

- 先讀要查的 issue，再一頁一頁讀已合併的清單，讀到早於最早那張 issue 的 PR 為止。
- 上限是 1000 筆已合併的 PR，`--pr-limit` 可以另給；沒有合併就關掉的不算，整份清單另有 30 頁的上限。到了上限才是 `unknown`，原因寫出讀到哪一天。
- 中間有一頁讀不到時，前面讀到的照算，只有它蓋不到的 issue 是 `unknown`。那幾張的答案帶 `merged_unread`，`/idd-list` 只對它們說沒有查完。
- 每一頁與前一頁重疊，讀的途中有 PR 離開清單也不會漏掉往前移的那幾筆；接不上時算讀取失敗。
- open 的清單也一頁一頁讀，最多 1000 筆（原本 100 筆）：它沒有同樣的界線可用，所以讀到底。到了上限仍是 `unknown`；rest mode 的 `start` 這時不開始新的 run，直接說明原因（規格 `idd-all-rest`）。

## Non-Goals

- `issue-prs.py` 等其他也讀 PR 清單的程式照舊，不改成重疊的頁。
- 不改證據種類與判定規則。

## Success Criteria

- 比前 100 筆更早的 issue 得到 `clear` 或 `blocked`，而且只讀到需要的那一頁。
- 比清單新的 issue 仍只讀一頁。

## Impact

- Affected specs: `idd-existing-work-lookup`, `idd-all-rest`（requirement「Open pull requests are handled before the issues」的全文在 `2026-12-25-idd-940-clone-put-elsewhere` 的紀錄）
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/check-existing-work.sh, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/lib/gh_rest.py, plugins/issue-driven-dev/scripts/lib/issueprs.py, plugins/issue-driven-dev/scripts/pr-ref-index.py, plugins/issue-driven-dev/scripts/tests/idd-list-merged-work/test.sh, plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh, plugins/issue-driven-dev/references/pr-issue-matching.md, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/CHANGELOG.md
