**GitHub-side tracker**: #497

## Problem

`idd-plan` 發現上次中斷留下的 change 時，直接把名稱寫進 plan。plan mode 只呈現 Implementation Plan，核准後 `idd-implement` 就 apply 那份沒有人看過的 proposal 與規格修改。

## Root Cause

- `idd-plan` Step 2 的查詢只決定 plan 行寫哪個名稱，沒有任何一步讓人看到 change 的內容，或選擇不要它。

## Proposed Solution

照 2026-12-17 的維護者決定，不做 digest 綁定，只做一件事：

- `idd-plan` 發現開著的 change 時停下來問：丟掉它、核准計畫後重新 propose，或先把 proposal、規格修改與 tasks 貼出來看，核准計畫就是連同它們一起核准。
- 兩個動作由新的 `scripts/leftover-change.py` 做。丟掉的 change 搬進 `.git` 裡留一份。

## Non-Goals

- 不比對貼出的內容與之後 apply 的檔案。
- 不改 `idd-implement` 對「最新 plan 點名同一個 change」的處理。
- 不改 `spec-change.py`。

## Success Criteria

- 沒有貼出內容之前，plan 行不會寫上開著的 change。
- 丟掉的 change 完整保留；移除的 commit 失敗時，change 回到原位。
- 問不到人時，change 原封不動，也沒有貼 plan。

## Impact

- Affected specs: `spec-on-every-issue`, `concurrent-session-tree-lock`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/leftover-change.py, plugins/issue-driven-dev/scripts/tests/leftover-change/test.sh
  - Modified: plugins/issue-driven-dev/skills/idd-plan/SKILL.md, plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/idd-tree-lock.sh, plugins/issue-driven-dev/scripts/idd-clone.py, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/references/worktree-isolation.md, plugins/issue-driven-dev/references/working-tree-writers.md, plugins/issue-driven-dev/CHANGELOG.md
