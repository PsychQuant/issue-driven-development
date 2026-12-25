**GitHub-side tracker**: #976

## Why

在主工作樹的 `main` 上做完一張 issue、還沒 push 時，`/idd-all rest` 看不到那些 commit，會把同一張交出去，從 `origin` 重做一次。`next` 只讀本機 `idd/` 底下的 branch（#857）。

## What Changes

- 本機的預設 branch 也讀，與這個 repo 記得的 `origin/<預設 branch>` 比較。哪個 commit 屬於哪一張，沿用 #857 的規則與同一支函式。
- `origin` 已經有另一個內容相同的 commit 時不算，例如 cherry-pick 或 rebase merge。
- 這樣的 issue 記為 `existing work`，原因寫出 branch、commit 與接著可以做的事；`start` 的清單把它另列。
- 沒有 `origin/<預設 branch>` 可以比時，那些 commit 指名的 issue 記為無法判斷，不交出；`start` 說明，兩處都寫出取得那個 ref 的指令。
- `idd/` branch 與本機預設 branch 共有的 commit 算預設 branch 的，原因不會說預設 branch 沒有它。
- 這些本機 branch 裡有 git 當成壞掉而略過的一條時，`start` 與 `next` 以 3 結束。
- 交出之前再讀一次本機的 branch 與 commit。
- 本機預設 branch 上有 open PR 沒有的、同一張 issue 的 commit 時，那個 PR 留給人。

## Non-Goals

- 不在啟動 rest 的 repo 裡 fetch 或 push，也不把找到的 commit 當成已驗證或可以結案。
- 不改 `check-existing-work.sh` 與單張流程：使用者指名一張時，本機的 commit 可能正是他要接著做的。
- 好幾個 commit 在 `origin` 被 squash 成一個時認不出來，那幾張仍然擋住，原因寫出怎麼往下走。
- 不看其他本機 branch、沒有 branch 的 commit，以及別的 clone。

## Success Criteria

- 本機預設 branch 與 `origin` 分岔、名稱不是 `main`、沒有 checkout、在 linked worktree 或 shallow clone 裡，都擋得住。
- commit 已經在 `origin` 時照常交出；沒有被指名的 issue 照常交出。
- direct-commit 的 run 自己的 commit 不擋任何一張。

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/CHANGELOG.md
