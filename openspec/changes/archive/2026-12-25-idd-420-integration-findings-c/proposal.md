**GitHub-side tracker**: #420

## Problem

整合審查找到四個缺口。只存本機的附件（#420）遇到 linked worktree、獨立 clone（#880）與 Current Status 的更新（#350）時，會被上傳、被刪掉，或從 issue 上消失。

## Root Cause

- `attach-upload.py` 把「這裡找不到設定」讀成「可以上傳」。設定檔沒有被 git 追蹤，linked worktree 與 clone 常常沒有它，或只有最上層那一份。
- `idd-clone.py cleanup` 只看最上層的 `.claude/.idd`，子目錄裡的附件被 git 忽略，所以沒有人看到。
- `attach-upload.py` 把表格接在 issue body 的最後面，那裡是 `## Current Status` 的範圍，下一次 `idd-update` 會重寫它。
- `/idd-all` 從零開始、資料夾由別的 session 使用時，仍然把附件交給那個資料夾。

## Proposed Solution

- 在 linked worktree、IDD 建的 clone 與它們的 submodule 裡，另外讀主資料夾同一個位置的設定。那裡是 `local` 就不上傳，讀不出來就停下。
- cleanup 看每一層的附件資料夾，刪除之前再看一次。
- 表格與「未上傳」清單寫在 Current Status 上方，先前寫在下面的搬上去。
- `/idd-all` 在資料夾確定之後才處理附件。

## Non-Goals

- 不改哪些情況會把設定檔複製進 clone。
- 不改 `idd-update` 認得的更正區塊清單。

## Success Criteria

- 主資料夾的設定是 `local` 時，從它建的資料夾裡附加檔案沒有任何 `gh release` 呼叫。
- clone 的子目錄裡有只存本機的附件時，`cleanup` 以 5 結束並寫出檔名。
- `idd-update` 之後，附件的表格還在 issue 上。

## Impact

- Affected specs: `issue-attachments`, `concurrent-session-tree-lock`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/attach-upload.py, plugins/issue-driven-dev/scripts/idd-clone.py, plugins/issue-driven-dev/scripts/lib/workdirs.py, plugins/issue-driven-dev/scripts/lib/current_status_splice.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/worktree-isolation.md, plugins/issue-driven-dev/rules/process-attachments.md
  - New: (none)
  - Removed: (none)
