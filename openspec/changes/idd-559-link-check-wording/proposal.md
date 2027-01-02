**GitHub-side tracker**: #559

## Problem

`spec-on-every-issue` 的兩條 requirement 沒有寫完四種情況，照規格判斷不出現在的回答對不對：

- Example「markers in submodules」有三列寫搜尋以 128 結束，程式與測試要的只是「不是 0 也不是 1」。另一列（空的物件檔）的結束碼已經因為 git 改版變過一次。
- submodule 的物件只由 replace ref 提供時，`links` 回 `error`，雖然 git 讀得到那個檔案。requirement 沒有寫。
- `specs/` 底下的非 UTF-8 路徑只在 base 時，`links` 也回 `error`。requirement 沒有寫是哪個 revision，Example 只有 head 的列。
- 頂層目錄的名稱不是合法 UTF-8 時，`links`、`archived`、`preflight` 照常回答。沒有 Example，也沒有測試。

## Root Cause

- 規格描述的是寫它那時候的 git，不是程式實際要求的條件。
- 後三種情況是 #548 的 verify 發現的，只記在 #559，沒有寫回規格。

## Proposed Solution

程式不改，改規格去寫它現在的行為，每一種情況補一項測試：

- 三列的「exit code 128」改成「a code other than 0 or 1」。空物件檔的那一列本來就寫明會因 git 的版本而不同，不改。
- requirement 寫明只由 replace ref 提供的物件算缺少，Example 加一列。
- requirement 寫明兩個 revision 都算，原因文字不說是哪一個，Example 加一列。
- 為名稱不是合法 UTF-8 的頂層目錄加一個 Scenario 與 Example。

這四種做法是我們照 #559 留言裡的建議選的，維護者沒有回答過，之後可以改。

## Non-Goals

- 不改 `links` 的任何回答，也不改原因文字。
- 不處理 replace ref 提供的檔案裡有標記的情況：`links` 讀得到那個標記，仍回 `ok`（#559 的第 11 點）。
- 不寫「和其他名稱一樣」這種概括的句子：這種目錄的 linked worktree 裡，`preflight` 仍以解碼錯誤結束；`archive-ref` 與 `link-base` 印出這個名稱時，輸出不是合法 UTF-8。新的 Scenario 因此只寫一般的 clone 與三個子指令。
- 不處理 #559 留言補充的第 9 到 13 點與第 16 到 20 點。

## Success Criteria

- 新的列各有一項測試，對改動之前的程式就通過。把程式改成另一種答法時，那一項測試失敗。
- 主規格與改動之前比，只有上面列的幾行不同。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/tests/spec-change/test.sh, plugins/issue-driven-dev/CHANGELOG.md
