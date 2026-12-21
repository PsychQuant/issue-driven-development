**GitHub-side tracker**: #817

## Why

`## Implementation Complete` 的清單只在 `/idd-implement` Step 5 寫一次。verify 之後的修正輪只多出 commit，沒有任何一步重貼清單；`idd-close` Step 0 只讀最新一則的勾選狀態。多輪 verify 的 issue，清單過時是常態，而結案時沒有任何提示。#324 只處理了能機械判定的一種（清單點名的檔案被本 issue 新增又刪除）。

這件事有兩端：讀的一端（結案時提示）與寫的一端（修正輪結束時重貼清單）。這個 change 決定並實作讀的一端；寫的一端不做，理由在 Non-Goals。

## What Changes

- 新增 `scripts/ic-stale.py`：找出最新一則 `## Implementation Complete`（與 `spec-change.py ic` 同一條規則），列出它之後的三種東西：沒通過的 verify 報告、這張 issue 的已合併 PR 上晚於它的 commit、本機歷史裡晚於它且引用這張 issue 的 commit。
- PR 被合併成的那個 commit 不算。IC 在合併之前貼出，squash commit 在它之後、subject 又帶 issue 號；只比時間的話，每一張走 PR 的 issue 都會出提示。
- `idd-close` 在 Step 0 通過後跑它，把印出的行原樣呈現。這是提示：不問人、不擋結案、不算 Step 1.6 的 warning。
- `/idd-all` 的 orchestrated close 不因此停下，只把這幾行列進輸出。
- 讀不到的部分（PR、PR 上的留言、本機歷史）照實印出，不當成「沒有」。

## Non-Goals

- 寫的一端（修正輪結束時重貼一則 `## Implementation Complete`）。它要改 `idd-verify`、`idd-all`、`idd-implement` 三份 SKILL.md；讀的一端已經涵蓋手動與 orchestrated 兩種結案，而且提示不讓 orchestrated close 停下，所以「只做讀的一端會讓每個有修正輪的 issue 停下」這個顧慮不成立。
- 判斷清單的哪一項過時。提示只說「之後還有這些」，由寫 closing summary 的人對照。
- 改 Step 1.6 的 warning 或〈Orchestrated close〉的六個停點。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-final-state`: Step 0 之後多一個只提示的檢查。
