**GitHub-side tracker**: #998

## Problem

PR 999 之後，這個 repo 的 `marketplace.json` 用 `git-subdir` 指定正式版本。`/idd-close` 的 Step 6.5 靠 entry 的路徑判斷 issue 改到哪個 plugin（#574），而它只認得 path 的 entry，所以在這個 repo 結案時，每一張 issue 又會被問要不要同步全部的 plugin。

## Root Cause

`marketplace-members.py` 把 `git-subdir` 當成「資料夾不知道」，沒有讀它的 `path`。條件 2 因此不成立，不會縮小範圍。

## Proposed Solution

- `git-subdir` 指向這個 repo，而 `path` 是 checkout 裡的一個資料夾、git 也追蹤裡面的檔案時，那就是 plugin 的資料夾，和 path 的 entry 一樣處理。
- 文件與訊息裡的 skill 名稱改成現在的 `harness-devtools:`；`plugin-tools:`、`mcp-tools:`、`cli-tools:` 已經沒有了。
- PR 999 最後一次審查剩下的兩個小問題：`marketplace-pins.py` 不接受以 `.` 或 `..` 結尾的 `path`（Claude Code 會裝到不完整的 plugin）；README 說明同時發兩個 plugin 而推不上去時，兩個 tag 都要刪。

## Non-Goals

- Step 6.5 要不要問同步、`plugin-update` 怎麼發布這種 plugin：由 PsychQuantAgent/che-plugin-devtools#135 與之後的發版流程處理。

## Success Criteria

- 改用 tag 的 repo 裡，只改到 CLI 的 issue 結案時得到 `untouched`，改到一個 plugin 的只列那一個。
- `path` 不存在、是絕對路徑、跑出 repo、空白，或資料夾裡沒有 git 追蹤的檔案時，不縮小範圍。

## Impact

- Affected specs: `distribution-detection`, `plugin-release-source`, `swift-executable`（只改一句的理由：裝到 `main` 內容的情況變少了）
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/marketplace-members.py, plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh, scripts/marketplace-pins.py, plugins/issue-driven-dev/scripts/tests/marketplace-pins/test.sh, README.md
