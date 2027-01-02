**GitHub-side tracker**: #996

## Problem

#996 的 verify 第 1 輪找到 23 件要修的事。最要緊的五件：

- Step 0.4 查過的 commit 沒有傳到後面。在那之後推上去的 commit 沒有人查過是誰的，run 照樣往下跑。
- 從 clone 的子資料夾開始時，接手的 branch 不會跟上預設 branch，衝突也不會留下來解。
- 雲端 session 中途停下而 branch 名稱遺失時，接手的 branch 上的 commit 沒有保留，訊息卻說沒有 commit。
- clone 只有最近幾個 commit 時，可以接手的 PR 會被拒絕，原因也不對。
- 維護者說過再跑一次 CI，只因為 check 還沒跑完而停下時，下一次又要他再說一次。

規格也有兩處和程式不一樣：它說和 rest 相比只放寬四項，實際上少查的不只四項；還有幾個行為沒有寫進規格。

## Root Cause

- `init` 只問「本機有沒有 GitHub 現在的 head」，而 branch setup 剛剛才把它抓下來，所以一定通過。
- `catch-up.sh` 先換到 repo 最上層才去問 run 的紀錄，而紀錄在開始的那個資料夾底下。
- `keep-commits.sh` 在 branch 空白時只找 `idd/N` 形式的名稱。
- Step 0.4 沒有問 clone 是不是完整的，也沒有問那一張 issue 本身的事。

## Proposed Solution

- `init` 多一個 `--take-head`：PR 與 clone 都要正好在 Step 0.4 查過的那個 commit，不然以 3 結束、不記錄。
- `catch-up.sh` 在 run 開始的那個資料夾問紀錄。`keep-commits.sh` 在 branch 空白時先讀 run 紀錄裡接手的那一條。
- Step 0.4 先把 clone 的歷史補齊，補不齊就回「讀不到」。
- `--retry yes` 在下一次失敗之前都算數，接手的 PR 也一樣。
- Step 0.4 多問 rest 已經有函式的幾件事，會讓 close stage 停下的就拒絕：疊在上面的 PR、issue 的作者與留言的人有沒有寫入權、還沒回答的問題、跳過的確認、meeting、刪掉的留言。維護者指名這一個 PR 就是回答的幾件事只提示：`parking-lot`、被擋住、前提有疑問、這個 clone 裡有別的 run 的紀錄。
- 規格把真正放寬的八項寫完整，也把沒有寫到的行為補上：帶 `--review` 時驗證的範圍與報告的位置、雲端 PR 正文的那一句、好幾個編號其中一個讀不到。
- `references/pr-takeover.md` 應該有的內容另成一條 requirement，有文字檢查。

## Non-Goals

- 宣告好幾張 issue 的 PR、一次好幾個 PR：仍是 #996 的第二批。
- `init` 不再問一次每個 commit 是誰的：commit 和查過的一樣，答案就一樣。
- Phase 5 的 `git push` 不改：那一行所有指名 issue 的 run 都用。

## Success Criteria

- 在 Step 0.4 與 branch setup 之間推一個 commit 時，run 停在 Step 0.7，什麼都沒有記錄。
- 規格的「and no others」是真的：rest 會留給人的每一件事，不是拒絕，就在八項裡。

## Impact

- Affected specs: `idd-all-pr-takeover`, `idd-pr-hitl-modes`（雲端 PR 正文那一列）
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/pr-takeover.py, plugins/issue-driven-dev/scripts/lib/takepr.py, plugins/issue-driven-dev/scripts/lib/openpr.py, plugins/issue-driven-dev/scripts/lib/intent.py, plugins/issue-driven-dev/scripts/lib/ghread.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/catch-up.sh, plugins/issue-driven-dev/scripts/keep-commits.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/pr-takeover.md, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/pr-takeover/test.sh, plugins/issue-driven-dev/scripts/tests/pr-takeover/fake-gh.py, plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh
