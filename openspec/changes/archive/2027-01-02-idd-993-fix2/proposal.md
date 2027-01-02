**GitHub-side tracker**: #993

## Problem

#993 的 verify 第 2 輪找到下面這些：

- `issue-ref.py` 現在接受任何順序的選項，以前 `--base` 要放在 `--range` 後面。requirement 沒有寫。
- repo 改過名時，`idd-verify` Step 0.5 與 `idd-report` 只找現行名稱。前面寫舊名稱的 commit 不算，requirement 沒有說。
- 兩處說明仍叫讀者用 commit 的筆數決定 `idd-verify` 的範圍，requirement 已經禁止這樣做。
- 兩列 Example 寫「a message whose third line is」，測試的訊息把參照放在第四行。

## Root Cause

- 參數的解析改寫成一個迴圈時，順序不再重要，只寫進了 script 的說明。
- 先取現行名稱是為了找到寫新名稱的 commit，那一輪只寫了找得到的那一半。
- `external-agent-delegation.md` 與 `idd-verify` Step 0 的說明沒有跟著 #348 改。

## Proposed Solution

- requirement 補上選項的順序，以及改名之後舊名稱的 commit 不算。程式不改。
- 兩處說明改成 `issue-ref.py --range`，和 `usecase-routing.md` 一致。
- 兩列 Example 改成「on a later line」。

## Non-Goals

- 不用舊名稱再查一次。
- 不改 `repo-current.py` 印的訊息，它已經印出兩個名稱。

## Success Criteria

- 六種選項順序印出同一個範圍，有測試。
- skill 與 reference 裡沒有用筆數決定範圍的說明，有測試。

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-report/SKILL.md, plugins/issue-driven-dev/references/external-agent-delegation.md, plugins/issue-driven-dev/references/pr-issue-matching.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh, plugins/issue-driven-dev/scripts/marketplace-members.py（只改一行註解）
