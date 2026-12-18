**GitHub-side tracker**: #324

## Why

`idd-close` Step 1.6 判定打勾項目的方式是「這個 path 有沒有被本 issue 的 commit 碰過」。新增與刪除都算碰過，所以一個由本 issue 的 commit 新增、之後又由本 issue 的 commit 刪除的檔案會通過：清單寫下時為真，關的時候檔案已經不在，兩層 gate 都放行。多輪 verify 的 issue 只多出 commit、不重貼清單，所以這是流程的常態。Pattern 1（測試檔）同形。issue 自己的例子（`docs/` 下的 `.md`）還落在 Pattern 3 的純 doc 豁免裡。

## What Changes

- 新 helper `scripts/close-final-state.py --grep <pattern>`：列出本 issue 的 commit 裡最舊一筆是新增、最新一筆是刪除的檔案，附刪除它的 commit 與（改名時）新的 path。查不成時結束碼 3、不輸出任何一行。
- Step 1.6 多一個照原文執行的區塊 `added-then-deleted`，算出 `ADDED_THEN_DELETED`、`ADDED_THEN_DELETED_PATHS`、`TEST_FILES_KEPT`、`FINAL_STATE_RC`；原本收集 commit 的兩行也加上標記（`issue-commits`），並由 `$NUMBER` 指派 `N`。
- Pattern 3：path 在那份清單裡就警告，這個檢查排在純 doc 豁免之前；豁免只免除「不在 commit 裡」的警告。pseudo-code 補上原本只寫在表格裡的豁免，兩份對齊。
- Pattern 1：本 issue 碰過的測試檔全部在那份清單裡時警告。
- 查不成（`FINAL_STATE_RC` 不是 0）記成一條警告。
- 警告的選項 (c) 寫明清單過時時的做法：補貼一則新的 `## Implementation Complete`，該項改成 `- [-]` 並寫原因。
- Orchestrated close 的規則不變（任何 Step 1.6 警告都停下、不 close）；requirement 的文字補上這一種警告，加一個 scenario。

## Non-Goals

- issue 的方案 2（最新一則 `## Implementation Complete` 之後又有 verify 失敗或新 commit 時提示清單可能過時），以及修正輪要不要重貼清單：另開 issue 一起決定。
- 不帶 path 的 bullet 是否過時：機械檢查看不出來。
- `--grep="#${N}"` 的詞界（#348）。
- 本 issue 以外的 commit 之後刪掉檔案的情形（晚結案時別的 issue 搬過檔）：依 Diagnosis 的選項 (a) 不警告。

## Capabilities

### New Capabilities

- `idd-close-final-state`: Step 1.6 對「本 issue 新增、之後本 issue 刪除」的檔案的判定與警告，以及 helper 的輸出與結束碼。

### Modified Capabilities

- `idd-pr-hitl-modes`: orchestrated close 停下的條件寫明含「對應的 artifact 已被本 issue 刪除」的 Step 1.6 警告；多一個 scenario。

## Impact

- Affected specs: `idd-close-final-state`（新）、`idd-pr-hitl-modes`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/close-final-state.py`
  - New: `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`（Step 1.6、Orchestrated close 表的 Step 1.6 那一列、鐵律一句）
  - Modified: `plugins/issue-driven-dev/CLAUDE.md`（Two-Tier Gate 表）
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
