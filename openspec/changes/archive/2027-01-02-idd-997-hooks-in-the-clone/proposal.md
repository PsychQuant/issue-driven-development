**GitHub-side tracker**: #997

## Problem

主資料夾的 `core.hooksPath` 指向一個被追蹤的資料夾、裡面有 `pre-push` 時，從 `idd-clone.py create` 建的 clone push，那個 hook 不會跑，而且沒有任何訊息。用 `pre-push` 當品質檢查的 repo，push 看起來和檢查全過一樣。

## Root Cause

- `git clone` 不複製 `core.hooksPath`（它記在 `.git/config`），也不複製 `.git/hooks` 裡的檔。`create` 只補了 `user.name` 與 `user.email`。
- 沒有 hook 時 git 不印任何東西，push 之前的三個 skill 也沒有問過這件事。

## Proposed Solution

- `create` 建新的 clone 時，clone 跑得了一樣的 hook 才把 `core.hooksPath` 設進去（規格裡的四個條件），並在 stderr 印一行 `hooks:` 說明結果。
- 新的 `idd-clone.py hooks --cwd <dir>`：主資料夾會跑、`<dir>` 不會跑的 hook，印一行。`/idd-all` Phase 5、`idd-implement` Step 5.5、`/idd-all-chain` Phase 3 在 push 之前呼叫它，報告照抄那一行。
- `cleanup` 自己下的 git 指令不跑 clone 的 hook。

## Non-Goals

- 不複製 `.git/hooks` 裡的檔，只說出來。
- rest mode 的資料夾維持不帶 hook，只多了 push 之前的那一行。
- 提示不擋 push。
- git 新版本從設定檔讀的 hook（`hook.<name>.command`）不看。

## Success Criteria

- 主資料夾的 hook 在一個被追蹤、`origin` 也有的資料夾裡時，從 clone push 會跑它；它失敗時 push 也失敗。
- hook 不會跑時，`create` 與 push 之前都有一行說出是哪些 hook。
- 帶過去之後，clone 裡的 commit 不會因為少了沒有被追蹤的檔而失敗（舊版 husky）。

## Impact

- Affected specs: `concurrent-session-tree-lock`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/idd-clone-hooks/test.sh
  - Modified: plugins/issue-driven-dev/scripts/idd-clone.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/references/worktree-isolation.md, plugins/issue-driven-dev/CHANGELOG.md
