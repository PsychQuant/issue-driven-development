**GitHub-side tracker**: #996

## Problem

`/idd-all` 停在 PR 之後（雲端 session、帶 `--review`、guardrail 沒過，或 `/idd-implement` 開的 PR），沒有一個指令可以接著把它收尾。`/idd-all --pr 34` 會被讀成「issue 34，強制走 PR」，Step 0.4 發現 34 是 PR 就停下。`/idd-verify --pr 34` 只貼報告，不修也不合併。`/idd-all rest` 會接手 open PR，但沒有人指名，所以有疑問的都留給人。

## Root Cause

- Step 0.4 只接受 issue 的編號。
- 「這條 branch 是不是這個 run 的」在好幾個地方各自用 `idd/N` 的名稱判斷，別的名稱推不出去、跟不上預設 branch，也過不了 Phase 5。
- 和預設 branch 衝突時，`catch-up.sh` 一定把合併收回，沒有接著解的路。

## Proposed Solution

- GitHub 的 issue 與 PR 共用一組編號，所以由新的 `scripts/pr-takeover.py` 查 34 是哪一種。是 PR 就接手：issue 從 PR 讀出來，在它原本的 branch 上跑 Phase 4 之後的步驟。是 issue 時每一種寫法的意思都不變。
- 能不能接手依封閉清單，用的是 close stage 與 rest mode 現有的函式。和 rest 相比只放寬四項：branch 的名稱、雲端 session 的 commit、正文裡由人合併的字句、和預設 branch 的衝突。
- 會讓 close stage 不合併、而且現在就看得到的事，在驗證之前就查，說明原因後停下。讀不到時也停。
- `close-stage.py init --take-pr` 再查一次，把 PR、branch 與 head 記進 run state。「這條 branch 是不是這個 run 的」由 `close-stage.py own-branch` 一個地方回答，`keep-commits.sh`、`publish-gate.sh`、`catch-up.sh`、Phase 5 都問它。沒有接手紀錄時，每一處的結果與訊息照舊。
- Phase 5 推之前由 `taken-pr` 再查 PR；只更新那一個 PR，標題與正文留著，只換驗證結果那一段。
- `catch-up.sh --keep-conflict yes` 把衝突的合併留在做到一半的狀態，解完用 merge commit 完成，不改寫歷史；解不了就收回，由人決定。
- close stage 只合併接手的那一個 PR，合併前把接手的條件再查一次。branch 不是 issue 的名稱時，合併後不刪。

## Non-Goals

- 宣告好幾張 issue 的 PR、一次好幾個 PR、疊在別的 PR 上的 PR：第二批，用 PR #970 的機制。這一批拒絕並說明。
- 雲端 session 的合併（#994）與雲端的 rest（#995）。
- 不把 draft 改成 ready，不改寫沒有 issue 編號的 commit。
- 這個帳號自己貼在 PR 上的驗證報告仍然擋住合併；要不要放寬是另一個決定。

## Success Criteria

- `/idd-all --pr 34` 從 Step 0.1 走到 Phase 5，commit 在 PR #34 原本的 branch 上，原本的 commit、標題與正文都還在，沒有新的 branch 或 PR。
- 清單上每一條不成立時都拒絕，說出原因與下一步，什麼都沒有改。
- 沒有接手紀錄時，別的名稱的 branch 照樣推不出去、也合併不了。

## Impact

- Affected specs: `idd-all-pr-takeover`（新）, `idd-pr-hitl-modes`, `idd-existing-work-lookup`（誰 import 比對規則的清單多一個 `scripts/lib/takepr.py`）
- Affected code:
  - New: plugins/issue-driven-dev/scripts/pr-takeover.py, plugins/issue-driven-dev/scripts/lib/takepr.py, plugins/issue-driven-dev/references/pr-takeover.md, plugins/issue-driven-dev/scripts/tests/pr-takeover/test.sh, plugins/issue-driven-dev/scripts/tests/pr-takeover/fake-gh.py
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/lib/openpr.py, plugins/issue-driven-dev/scripts/lib/intent.py, plugins/issue-driven-dev/scripts/catch-up.sh, plugins/issue-driven-dev/scripts/keep-commits.sh, plugins/issue-driven-dev/scripts/publish-gate.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CHANGELOG.md, docs/commands.md
