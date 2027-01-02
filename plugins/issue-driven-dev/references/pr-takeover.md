# 接手一個指名的 open PR（#996）

`/idd-all --pr 34` 接手 PR #34：在它原本的 branch 上解衝突、驗證、修，通過就合併並結案。走的是同一條 pipeline 與同一個 close stage，閘門一道不少。規格是 capability `idd-all-pr-takeover`。不指名、由 `/idd-all rest` 自己找 PR 的那一種見 `skills/idd-all/SKILL.md`〈先處理 open PR〉（#940）。

## 怎麼叫

GitHub 的 issue 與 PR 共用一組編號，所以 34 是哪一種由 `scripts/pr-takeover.py` 查，不由模型猜：

| 呼叫 | 意思 |
|---|---|
| `--pr 34`、`--pr #34`、`#34 --pr`、`#34`、PR 的網址；34 是 PR | 接手 PR #34。issue 從 PR 讀出來，不用給 |
| 同樣的寫法，34 是 issue | 和以前一樣：做 issue #34（有 `--pr` 時強制走 PR） |
| 一次給了 PR 與別的編號，例如 `#12 --pr 34` | 拒絕：只給 PR 的編號 |

`--review`、`--stop`、`--keep-branch`、`--accept-no-cross-model`、`--cwd` 照舊可以一起給。`--no-pr`、`--in-chain`、`rest` 不行。

## 哪些可以接手

全部成立才接手，封閉列舉，不得依性質相似類推。判斷只在 `scripts/pr-takeover.py` 與 `scripts/lib/takepr.py`：

1. PR 開著，是這個帳號開的，branch 在這個 repo（不是 fork），要合併進預設 branch。branch 叫什麼名字都可以，例如 `batch/x`、`claude/x`。
2. 正文宣告恰好一張 issue（以 `Refs` 開頭的行），那一張開著。標題、`idd/N` 形式的 branch 名稱、commit 都沒有指到別張。
3. 要合併進去的每一個 commit，GitHub 都說是這個帳號或 `claude`（雲端 session 用它 commit）的。作者欄誰都寫得出來，所以它不能單獨當證據，第 1 條的「這個帳號開的」也要成立。
4. 沒有 label、沒有請人 review、沒有 assign 給別人，標題沒有 WIP、DNM 這類字。
5. PR 上沒有人留言、review 或改過它，bot 也沒有要求修改。這個帳號自己的留言也算，包括 `/idd-verify --pr N` 貼在 PR 上的報告。
6. 現在看得到的合併條件都成立：每個 commit 都寫了 `#N`、沒有 close 關鍵字、沒有改 CI、合併不會發佈、沒有 `CODEOWNERS`、沒有提到帳號、不用 merge queue。
7. 沒有紀錄說它的 head commit 沒過 CI。
8. 那一張 issue 沒有別的 PR 或 branch，已經合併的 PR 也算。這個 clone 不是某個 rest run 的資料夾，裡面同名的 branch 沒有 PR 上沒有的 commit。

和 `rest` 相比，指名只放寬這四項（封閉列舉）：branch 的名稱、雲端 session 的 commit、正文寫著由人合併（`--review`、雲端、`ready to merge`），以及和預設 branch 有衝突。draft 可以接手，但 close stage 不合併 draft。

不成立時它印 `Stopped: Step 0.4: <原因> — <人可以做的事>`，什麼都沒有改。讀不到決定這件事的答案時也停，不猜：再跑一次同樣的指令。

## 步驟

1. **Step 0.4** 印 `→ Take over: PR #34 for #7 on batch/x`。之後每一步的 `N` 是 7。它印的其他 `→` 行（例如 PR 開了之後有人在 issue 上留言）先讀過再往下。
2. **Step 0.5** 的 branch setup checkout 那條 branch，不開新的。Step 0.5.1 只做 `reset`：Step 0.4 已經查過有沒有別的工作。
3. **Step 0.7** 的 `init` 帶 `--take-pr 34`：再查一次，把 PR、branch 與 head commit 記進 run state。之後「這條 branch 是不是這個 run 的」都由 `close-stage.py own-branch` 從那裡回答。`init` 失敗就停：沒有紀錄的接手不往下跑。
4. **Phase 2** 照舊：還成立的 Diagnosis 沿用，沒有才診斷（#350）。**Phase 3 跳過**，實作已經在 PR 裡。
5. **Phase 4** 先跟上預設 branch。衝突照下一節。接著驗證；要修的在這條 branch 上修，再驗證。先前的驗證報告都不算，一定重新驗證一次。
6. **Phase 5** 推到同一條 branch，更新同一個 PR：原來的正文與標題留著，只換兩個記號之間的驗證結果。推之前再查一次，PR 已經關掉、branch 已經刪掉、有別人推過或留過言，或 PR 被加了 label、請人 review 時就停，也不另外開 PR。雲端 session 這時仍照〈雲端保留 commit〉把 commit 推到那條 branch，不然它們會跟著 container 消失。
7. **Phase 5c** 的 close stage 只合併這一個 PR。branch 不是 `idd/N` 或 `idd/N-…` 時合併後不刪，因為別的工作可能還在上面。

## 解衝突

`catch-up.sh` 印 `→ Catch up: conflict-kept — … both changed: <檔案>` 時，合併做到一半，留在工作樹裡。

1. 逐檔解。先看兩邊各改了什麼：`git log --merge -p -- <檔案>`。兩邊的意圖都要留下來；不整檔選一邊。
2. 兩邊的意圖互相牴觸，或看不出哪一邊對，就不猜：`git merge --abort`。branch 回到原來的樣子，這次 run 停下，狀態是「需要維護者決定」，寫出是哪些檔、兩邊各是什麼。
3. 解完之後 `git add` 那些檔，用 `git commit -m "chore: merge origin/<預設 branch>, conflicts resolved in <檔案> (#N)"` 完成合併。不 rebase、不 amend、不 `--force`：原本的 commit 都還在，新的 commit 疊在上面。
4. 對新的 HEAD 跑一次 CI 閘門，和 `merged` 一樣：`bash "${CLAUDE_PLUGIN_ROOT}/scripts/idd-ci-gate.sh" run --commit <HEAD> --cwd "$CWD"`。沒過就先修。有 `CHANGELOG.md` 時確認條目還在 `[Unreleased]` 底下。
5. 進驗證。報告列出解過的檔案，人可以回頭看。

## 結束狀態

Phase 6 的報告寫三種之一：

| 狀態 | 什麼時候 |
|---|---|
| `State: merged and closed` | close stage 合併了 PR，`/idd-close` 結了案 |
| `State: waiting for <什麼>` | 沒有要人決定的事，只是還沒好：CI 還沒跑完；帶了 `--review`；雲端 session 停在 verified |
| `State: needs the maintainer: <決定什麼>` | 其他的停下：解不了的衝突、驗證後還有沒解決的 finding、PR 是 draft、有人留言或加了 label、commit 沒有寫 `#N` |

- draft 不自動改成 ready：要不要開始讓人審由人決定。改成 ready 之後再跑一次同樣的指令，或只再跑 close stage（[`close-stage-rerun.md`](close-stage-rerun.md)）。
- 那一張 issue 沒有 Implementation Complete 留言時，合併之後 `/idd-close` 會停在 Diagnosis 裡沒有打勾的項目。狀態寫 `needs the maintainer`，列出是哪幾項。
- 中斷的接手可以再跑一次同樣的指令。本機的 branch 有還沒推的 commit 時它會拒絕並說明：先 `git push origin <branch>`。

## 還不行的

宣告好幾張 issue 的 PR、一次好幾個 PR、疊在別的 PR 上的 PR：這一批拒絕並說明原因（#996 的第二批）。雲端 session 照舊停在 verified，不合併（#416）。
