**GitHub-side tracker**: #940

## Problem

rest mode 接手 open PR 之前，會看啟動它的 repo 裡有沒有人正在做同一張 issue。它找 clone 只看主工作樹底下的 `.claude/worktrees/clone-<N>`。#880 之後，`idd-clone.py create --dir` 可以把 clone 放在任何地方，那種 clone 看不到，同一條 branch 就可能有兩個 session 在做。

## Root Cause

- #940 與 #880 是兩個分開的 branch，合在一起時沒有把後者的紀錄接到前者的檢查。

## Proposed Solution

- 接手之前多讀一次那份紀錄（`scripts/lib/workdirs.py` 的 `given_places`）。有這一張的 clone 就留給人，並寫出位置與清掉它的指令。
- 紀錄裡有、但那個位置現在沒有東西時也留給人：`idd-clone.py` 自己也把它當成可能暫時不在。原因裡寫出忘掉那筆紀錄的指令，與 `idd-clone.py` 印的相同。
- 紀錄讀不到時留給人。

## Non-Goals

- 別台機器上的 clone 仍看不到。
- 沒有 PR 的 issue 照原來的四個問題，不多問這一個。

## Success Criteria

- `create --dir` 放在別處的 clone 會擋下接手，從 linked worktree 啟動時也會。
- `cleanup` 之後不再擋。

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/lib/workdirs.py, plugins/issue-driven-dev/scripts/idd-clone.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh, plugins/issue-driven-dev/CHANGELOG.md
