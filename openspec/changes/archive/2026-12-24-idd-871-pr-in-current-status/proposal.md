**GitHub-side tracker**: #871

## Problem

`check-existing-work.sh` 對一張在自己的 Current Status 寫了 `**PR**: #N` 的 issue 回答 `clear`，開工的 skill 就可能把那個 PR 已經做的事再做一次。

## Root Cause

- 證據只從 PR 的內文、branch 名稱與 commit 訊息來；issue 自己的正文沒有讀。

## Proposed Solution

- 證據的封閉列舉加一種 E7：issue 的 `## Current Status` 裡 `**PR**:` 那一行點名、還開著的 PR。
- issue 作者有寫入權時與 E1 同樣算數；沒有寫入權時只列出，因為任何人都能開 issue。

## Non-Goals

- 不比對內容相似。沒有人寫下來的關聯，檢查仍然看不到。
- `idd-close` 的 PR gate 不變（E1 與 E2）。
- 程式與 issue 分開兩個 repo 時，正文點名的程式 repo 的 PR 不查。

## Success Criteria

- Current Status 點名的 open PR 使結果成為 `blocked`（自家 branch 時 `resume`），理由寫出是哪一個 PR。

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/check-existing-work.sh, plugins/issue-driven-dev/references/pr-issue-matching.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/CHANGELOG.md
