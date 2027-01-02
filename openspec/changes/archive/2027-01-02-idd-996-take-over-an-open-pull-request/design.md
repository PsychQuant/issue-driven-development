## Context

`/idd-all rest` 已經會接手 open PR（#940）：設好 PR 原本的 branch，從 Phase 4 開始，更新同一個 PR，由 close stage 合併。那裡沒有人指名，所以規則很嚴：branch 一定要是 `idd/N`，commit 一定要是這個帳號的，正文有一句「由人合併」就留給人，有衝突也留給人。

停在 PR 的情況多半正好不符合這些：雲端 session 的 branch 是 `claude/…`，commit 由 `claude` 做，正文寫著由人合併。

在沒有改動的程式上用 `batch/x` 這條 branch 試過：`keep-commits.sh --check yes` 以 2 結束、`publish-gate.sh` 以 64 結束、`catch-up.sh` 略過，Phase 5 abort。

## Goals / Non-Goals

**Goals:**

- 人指名一個 PR，`/idd-all` 就接著做到合併並結案，或停在寫明的狀態
- 放寬的只有列出來的四項，其他檢查照舊
- 沒有接手時，每一支程式的結果都不變

**Non-Goals:**

- 一個 PR 好幾張 issue、一次好幾個 PR、疊在一起的 PR（第二批）
- 雲端 session 的合併（#994）

## Decisions

### `--pr 34` 的意思由編號決定

GitHub 的 issue 與 PR 共用一組編號，所以 34 是哪一種查得到。`--pr 12` 在 12 是 issue 時照舊是「做 issue 12，強制走 PR」；34 是 PR 時才是接手。改變的只有本來會停下來的那一種。

替代方案：另外做一個旗標（`--take-pr 34`）。否決：issue 的標題就是 `/idd-all --pr N`，而且查得到的事不必要求人記兩種寫法。

### 判斷放在 Step 0.4，不放在讀參數的程式

`rest-queue.py args` 照舊把這些寫法回成 `other`。它不連網，而 34 是哪一種要問 GitHub。

### 共用 rest 的函式，只傳入放寬的項目

`openpr.check_open` 加 `let`、`check_accounts` 加 `also`、`check_people` 加 `draft`，rest 的呼叫不變。不另外寫一份規則，兩份會慢慢不一樣。

### 雲端的 commit 算這個帳號的，但要兩個條件

GitHub 從 commit 的 e-mail 判斷作者，任何推得進來的人都寫得出 `claude`。所以 `claude` 的 commit 只在 PR 由這個帳號開的時候才算。

### branch 由 run state 認，不由旗標認

`own-branch` 只讀 run state。如果每一支腳本各加一個「這條可以」的旗標，任何一次呼叫都放得過去；run state 只有 `init --take-pr` 寫得進去，而它寫之前會再查一次 PR。`init` 失敗時，接手的 run 就停。沒有接手的 run 在 `init` 失敗時仍會往下走到 verified，這一點不變。

`close-stage.py handover`（從 linked worktree 換到 clone）不改：它的封閉清單在 capability `concurrent-session-tree-lock`，而且只有實作階段會用到，接手的 run 不跑實作。

### 衝突留給執行的模型解

`catch-up.sh` 不解衝突，只在有 `--keep-conflict yes` 時把合併留著並列出檔案。怎麼解寫在 reference：兩邊的意圖都留下，看不出哪一邊對就收回。解完的樹一定經過 CI 閘門與完整的一輪驗證。

替代方案：rebase。否決：會改寫別人可能已經取用的 commit，也需要強制推送。

### 合併後，不是 issue 名稱的 branch 不刪

`batch/x` 這種 branch 可能還有別的 PR 疊在上面，或是某個雲端 session 正在用。刪錯很難察覺，留著只是多一條 branch。之後可以改。

### 推之前 PR 已經不一樣時

`taken-pr` 在 Phase 5 推之前再查一次。PR 被關掉、被加了 label、有人留言或推過，就停，也不開新的 PR。雲端 session 這時仍把 commit 推到那條 branch（capability `cloud-session-runtime` 的規則），不然它們會跟著 container 消失。

## Implementation Contract

**行為**：`/idd-all --pr 34` 印 `→ Take over: PR #34 for #7 on batch/x`，之後每一步的 issue 是 7。Phase 3 跳過。結束時報告寫三種狀態之一。

**失敗**：不能接手時印 `Stopped: Step 0.4: <原因> — <人可以做的事>`，結束碼 1，沒有 branch、commit 或 run state。讀不到時也停，訊息說是讀不到。`init --take-pr` 不成立時以 3 結束，不寫 run state。

**驗收**：

- `pr-takeover` suite：四種寫法、每一條拒絕的理由、每一個讀不到的答案、SKILL.md 自己的區塊從頭走到推上去（本機與雲端，bash 與 zsh）
- 沒有接手紀錄的 `batch/x` 在每一處照樣被拒絕，訊息逐字相同
- `close-stage`、`catch-up`、`rest-queue`、`cloud-session` 等既有 suite 不變

## Risks / Trade-offs

- [合併很難乾淨地復原] → 放寬的只有四項；驗證、CI、commit 的 issue 編號、關閉關鍵字、別人的留言都照舊擋，合併前再查一次
- [解衝突可能改掉對方的內容] → 一定重新驗證，報告列出解過的檔案
- [這個帳號貼在 PR 上的驗證報告會擋住接手] → 一開始就說明，不等驗證跑完；要不要放寬留給維護者
- [指名任何編號都多一次 GitHub 讀取] → 一次 REST 呼叫；讀不到時停下，和 Step 0.4 原本讀不到 issue 時一樣
