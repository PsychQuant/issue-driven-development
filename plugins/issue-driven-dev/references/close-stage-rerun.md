# 對同一個 commit 再跑一次 close stage（#517、#576、#811）

`/idd-all` 停在 close stage 時，verify 報告、PR 與 commit 都還在。只要 commit 沒變，可以只再跑 Phase 5c，不必再花一輪 verify。`close-stage.py run` 每一次都把每一道檢查重新跑過（從 GitHub 與 git 讀），沒有任何一道因為上次過了就略過。

## 什麼時候可以

全部成立（封閉列舉，不得依性質相似類推）：

1. 這次 run 指名 issue（不是 rest run 的一張），不帶 `--review`、`--in-chain`，也沒有 merge 或 push 過。Phase 6 的 `reset … --keep-stopped yes` 只替這種 run 留下 run-state 與結果檔。下一次 `/idd-all #N` 開始時會刪掉它們。
2. run 沒有過期：從最後一輪 verify 算起不超過 24 小時；沒有停止模式的 run 另外不超過建立後 7 天（最多兩輪 verify，更久的是先前某次 run 留下的紀錄）。
3. branch 的 HEAD 就是 verify 審過的 commit。有新的 commit 就要再一輪 verify。

期限不再放寬：run 開始之後別人在 issue 或 PR 上做的事，close stage 照樣從 run 開始的時間讀起，會停；但它讀的不是全部的前提，隔得越久，「報告還對」就越不可靠。

唯一從更早讀起的是被刪掉的留言（#350）：從還在 issue 上、作者算數的**最早**一則 Diagnosis 貼出的時間讀起（它比 run 早的時候）。那一則可能照被刪的留言寫，而 `idd-diagnose` 重新診斷時會讀先前的 Diagnosis，所以不從最新的一則讀起。留言已經看不到了，別的帳號在那之後有留言被刪，就停在 verified，由人審、由人合併，reason 寫明是哪一天刪的、最早那則 Diagnosis 是哪一天貼的。代價是很久以前刪掉的一則，即使後來完整重新診斷過，也會擋下自動合併。Diagnosis 讀 issue 到貼出之間被刪的，看不出來。事件多到一次讀不完時，被刪的留言另外單獨讀一次，標籤之類的事件不會把它們擠掉。

## 怎麼跑

結果 JSON 的 `rerun` 決定要不要先有人說：

| `rerun` | 停下的原因 | 怎麼再跑 |
|---|---|---|
| `anytime` | 等到時限 check 還沒跑完（`remote_ci_pending` 列出是哪幾個）、本機閘門沒設定指令或自己出錯 | check 跑完、設定補好之後，再跑 5c.1 的區塊 |
| `anytime` | 沒過的遠端 check 都是 GitHub 沒有啟動的 job，也沒有設定 `ci.command`（見〈遠端 check 沒有啟動〉） | 照 reason 的指令在 GitHub 上重跑，跑完之後再跑 5c.1 的區塊 |
| `anytime` | repo 要求的平台還缺哪一個（reason 寫 `guardrail 2 (platforms)`，`platforms_waiting` 列出平台，#919） | 在那個平台的機器上補好紀錄、或指定的 check 變綠之後，再跑 5c.1 的區塊；補之前再跑沒有用。reason 說閘門在這台機器過了而紀錄不在 issue 上時，缺的是這台的紀錄：補貼就好 |
| 沒有這一欄 | 同上，但 run 走 direct-commit，而且缺的有別的平台（#919） | 再跑沒有用：commit 只在這個 clone，別台機器看不到。要開 PR（`/idd-all #N --pr`） |
| `anytime` | GitHub 沒有回答某個 check 有沒有啟動、先前有沒有失敗（reason 寫 `not known:`） | 直接再跑 5c.1 的區塊 |
| `anytime` | 本機閘門代替沒有啟動的 check 通過了，但合併前再讀時遠端 check 變了 | 等遠端的 check 有結果，再跑 5c.1 的區塊；那時照新的結果決定 |
| `person` | 這個 commit 沒過檢查（本機 `fail`、`timeout`，或遠端 check 失敗） | 只在人明說要再跑一次時，5c.1 的指令加 `--retry yes` |
| 沒有這一欄 | 停在別的一道 | 原因處理好之後再跑 5c.1 的區塊 |

人只要說「#N 的 close stage 再跑一次」。run 自己不重跑失敗的檢查：偶發失敗的測試重跑幾次總會過，那樣通過的不是證據。沒有次數上限，每一次都要人說；人說的那一次若只是等到時限而停（`anytime`），再跑不必重問，下一次失敗才用掉。`Next:` 寫成問題，例如「本機 CI 在這個 commit 上失敗了 1 次，要再跑一次嗎？」。

rest run 接手的 open PR（#940）沒有人點名，所以更嚴：`next` 交出之前、close stage 開始時與合併前都看有沒有紀錄說這個 commit 沒過 CI，有就停，`--retry yes` 也不放行。紀錄是封閉列舉：run-state 的 `ci_failures`、結果檔的 `ci_failed_commit`（沒過 CI 的那個 commit；之後的呼叫停在別的原因時也留著）、閘門存下的 `idd-ci-gate-<sha>.json`，以及 issue 上受信任、寫著這個 commit 的 `## Local CI:` 留言中每個平台最新的一則（沒寫平台的紀錄蓋過它之前的每一則）。要再試就由人指名 `/idd-all #N`。

結果帶 `ci_attempt`（這是同一個 commit 的第幾次）與 `ci_earlier_failures`（先前每一次的結果與時間）。Phase 6 的回報寫出第幾次；`ci_earlier_failures` 不是空的時，呼叫 `/idd-close` 的指示多一句，請它在 `### Verification` 列出每一次的結果。

之後照 5c.2 到 5c.4 與 Phase 6 走完。

同一張 issue 的 close stage 一次只跑一個：另一個還在跑時，後來的那一個直接停，什麼都不寫。合併或推送之前還會重查期限，以及這段時間有沒有記下這個 commit 的 CI 失敗。

## 等遠端 check 的時間

`ci.mode` 是 `remote` 時，等 `ci.remote_wait_seconds` 秒（[`config-protocol.md`](config-protocol.md) 的 `ci` 欄位），沒設是一小時；指令帶 `--ci-timeout` 時以它為準。設定了 `ci.command` 時，最後可能還要跑一次本機閘門（〈遠端 check 沒有啟動〉），最久再加上 `ci.timeout_seconds`。

## 遠端 check 沒有啟動（#888）

`ci.mode` 是 `remote` 時，GitHub 有兩種 job 一個步驟都沒有跑，卻以 `cancelled` 或 `failure` 結束：沒有分配到執行機器，以及帳務問題（付款失敗、額度用完）。它們沒有檢查過這個 commit，所以不記成這個 commit 的 CI 失敗。

判斷要 GitHub 給的證據，下面全部成立（封閉列舉，不得依性質相似類推）；有一項不成立就當成失敗，讀不到則是「不知道」（見下面）：

1. check 來自 GitHub Actions 的 workflow run，連結是這個 repo 的一個 job。
2. 那個 job 就是這個 check：名稱、commit、workflow run 與結論都相同，而且已經結束。
3. job 的步驟是空的。
4. 它的 check run 有一則註記，開頭是 `The job was not acquired by Runner of type …` 或 `The job was not started because …`。

時間很短不算證據。被人取消、因為有較新的 run 而取消，註記不是這兩句，照舊算沒過。

`gh pr checks` 每個 check 只列一次，就是最新的那一次。失敗的 job 重跑一次而沒有啟動，清單上就只剩「沒有啟動」。所以只要有 job 沒有啟動，就讀這個 commit 的每一次 check run（`commits/<sha>/check-runs?filter=all`，每一頁）。最新一次沒有通過、也不是還在跑的 check（包括現在被略過的，和清單上已經沒有的），下面任何一項成立就算失敗（封閉列舉，不得依性質相似類推）：

1. 同名的 check run 有一次不是以 `success`、`skipped`、`neutral` 結束，而且照上面四項不是沒有啟動。
2. 這次 run 記過它在這個 commit 上失敗（`ci_earlier_failures`）。加 `--retry yes` 也一樣，要等它在 GitHub 上真的跑完。

先前的某一次還沒有結束時，和還在跑的 check 一樣等它。

**通過的 check 也可能蓋住另一個同名的 job**：同一個 workflow 的兩個 job、名稱沒有用到變數的 matrix、兩個 `name:` 相同的 workflow 檔，在清單上可能只剩一項。所以清單上全部通過的名稱，也要看這個 commit 上其他同名的 check run。通過的那一次只在 API 顯示是「同一個 job 重跑」時才蓋得過先前的，下面兩項都要成立（封閉列舉，不得依性質相似類推）：

1. 某個 workflow run 最新的 attempt（`actions/jobs/<id>` 的 `run_attempt`）裡，這個名稱的 job 全部以 `success` 結束，而且個數不少於要蓋過的那一次所在的 attempt。
2. 那個 attempt 是同一個 workflow run 裡較晚的，或屬於另一個 workflow run，而兩者的 workflow、event、branch 相同，編號較大（`actions/runs/<id>` 的 `workflow_id`、`event`、`head_branch`、`run_number`）。

GitHub 的回答少了這些欄位就不算蓋過。沒有蓋過的那一次：失敗就算失敗，沒有啟動就算沒有啟動，還沒有結束就等它。這些只在清單上有沒有啟動的 job 時才讀；沒有的話照舊以 `gh pr checks` 的清單為準，同名的 job 互相蓋住時看不出來。

**讀不到不是失敗，也不是通過**：上面要讀的 job、註記、check run 清單或 workflow run，GitHub 沒有回答（例如 502）或清單不完整時，close stage 這一次停下，reason 寫 `not known:`、是哪一個 check、GitHub 回答了什麼（例如 `HTTP 404`），本機閘門不代替。這不記成這個 commit 的 CI 失敗，`rerun` 是 `anytime`。同一次讀到別的 check 真的失敗時，只記那一個。回答是 403 或 404（流量限制除外）時，再跑幾次都一樣：reason 請人檢查 `gh` 的 token 能不能讀這個 repo 的 Actions 與 Checks，改好再跑。

`needs` 的 job 沒有啟動時，後面的 job 會被略過，而 GitHub 不說明一個 job 是因為這樣，還是因為自己的條件而略過。同一個 workflow run 裡被略過的 check 只在 reason 與 `ci` 寫出名稱（`skipped, perhaps because of that`），不算失敗。

| 沒過的 check | `ci.command` | close stage |
|---|---|---|
| 有一個真的失敗 | 有沒有都一樣 | 照舊停下，記成失敗；reason 另外列出沒有啟動的 |
| 全部沒有啟動 | 有設定 | 等其他 check 跑完，在本機對同一個 commit 跑閘門（`idd-ci-gate.sh run --mode local`），由它決定；這次 run 先前替這個 commit 留下的 pass 可以沿用，不再跑一次（#659 的條件，雜湊與 `status --mode local` 比對）。結果的 `ci` 寫明原因。合併前再讀一次遠端 check：有任何一個失敗、還在跑或讀不到就停；原本沒有啟動的 job 已經重跑，就算通過了也停，因為 `needs` 它的 job 可能還沒有開始，清單上仍是上一次的 `skipping` |
| 全部沒有啟動 | 沒有設定 | 等其他 check 跑完後停下，reason 寫明原因、重跑的指令（`gh run rerun <run id> --failed`）與怎麼設定 `ci.command`。帳務問題要先處理好，重跑才有用 |

branch 的規則要求那個 check 時，本機閘門通過了 GitHub 還是會拒絕合併。這時 reason 帶重跑的指令，不記成 CI 失敗；check 跑完之後再跑 5c.1 的區塊。helper 不先查規則：它不是每個帳號都讀得到。

本機模式（`ci.mode` 不是 `remote`）不受影響：遠端 check 只回報，`remote_ci_failed` 裡沒有啟動的那一項會寫明 `did not start` 與原因。run 不自己在 GitHub 上重跑 job。

## 維護者決定合併一輪沒過的 verify（#641）

close stage 不合併的一輪，維護者可以決定照樣合併。只在他這次對話裡說要合併這一份報告時做，順序是：

1. 報告裡還留著的 finding 合成一張 follow-up issue。
2. 用 `idd-comment` 的 decision 加 `--approve-merge=<報告的 comment id>` 記下他的決定。`--quote` 是他的原話，不得代擬；核准的那一行由 `close-stage.py approval-line` 印出，照抄。這必須是報告之後最新的一則 Decision。
3. 跑 5c.1 的指令，加上 `--accept-report <報告的 comment id> --max-severity MEDIUM`（或 `LOW`）。之後照 5c.2 到 5c.4 與 Phase 6 走完。

核准的那一行是固定格式，寫出是哪一份報告（comment id 或網址）、哪一個完整的 commit、以及要合併：

```
**Merge decision**: merge verify report `<id>` of commit `<40 字元>`
```

寫那一則 Decision 的要是人的帳號，而且寫得進這個 repo（OWNER、MEMBER、COLLABORATOR），或就是 run 用的那個帳號（規則在 `scripts/lib/commentauthor.py`）。GitHub App 寫的不算，也不會讓它前面那一則核准繼續有效：最新的一則不是這種帳號寫的就停。

`run` 開始時與合併之前各讀一次。少一項、沒有引用原話、有兩行、留言被編輯、隱藏或刪除、之後又有另一則 Decision（收回就是這樣做），都停。

擱置的規則只有這四條（封閉列舉，不得依性質相似類推），第四條要核准的那一行明講：

| 規則 | 說明 |
|---|---|
| 這一輪在迴圈裡的答案 | 有停止模式時是判定表的答案；沒有時是「判定要乾淨」與兩輪的上限 |
| fix 的答案 | `next` 對這份報告回過 fix |
| 覆蓋率行 | `X / Y requirements addressed` 不完整 |
| 少了跨模型那一席 | 額度用完而沒跑，沒有別的缺口。只在核准的那一行寫明時（〈只差跨模型那一席〉） |

其餘照舊擋下：報告不是最新的、不是審這個 commit 的、讀不出來；有 finding 的嚴重度高於給的上限（HIGH 以上不能給）；有 `Rejected`、`Needs decision` 或嚴重的 Follow-up；第四條以外的 reviewer 沒到齊或 verify 降級；CI；close 關鍵字；別人插手。無人值守的標記還在時一律拒絕，所以 run 不能自己用它。只用在 PR path 上指名 issue 的 run。

結果的 `merged_by_decision` 與 squash 訊息寫明這是決定、依據哪一則 Decision、擱置了哪幾條。

### 只差跨模型那一席（#890）

額度用完時跑的 verify 少了跨模型那一席，close stage 不自己合併。只差這一席而停下時，reason 會寫出這條路（`a person may decide to merge without that seat`）；還有 Blocking 或擋下合併的 In-scope fix、覆蓋率不完整、嚴重度沒有核對，或別的席位也缺時不寫；rest run 的一張與 direct-commit 沒有這條路，不會寫。維護者看過報告、明講沒有那一席也要合併時，照上面的順序做，差別只有核准的那一行：第 2 步的 `idd-comment` 再加 `--without-cross-model`，由 `approval-line --without-cross-model yes --cwd <那次 run 的 clone>` 印出：

```
**Merge decision**: merge verify report `<id>` of commit `<40 字元>` without the cross-model seat (its quota was used up)
```

第 3 步的指令不變。全部成立才擱置這一個缺口（封閉列舉，不得依性質相似類推）：

1. 核准的那一行以上面那一段結尾。沒有寫就停，reason 說要補的是哪一行。
2. 那個 clone 裡有 `verify-round.py check` 替這一份報告、這一個 commit 留下的紀錄，說那一席因為額度用完而沒跑（[`verify-round.md`](verify-round.md)〈只差這一席的紀錄〉）。報告自己怎麼寫不算證明。
3. `verify-gate.py` 重讀報告，除了那一席沒有別的缺口。Claude 的席位有缺、coordinator 代審（寫在 reviewers 那一行後面或報告任何地方都算）、那一席是被拒絕或派出後失敗，都照舊停。

擱置的只有「降級」這一件事，上面的其他檢查照做，包括嚴重度上限、`Rejected`、CI、別人插手。這種 run 也常超過兩輪：兩輪的上限本來就在表的第一條裡，兩個理由可以同時擱置。合併之前紀錄與核准再讀一次。

無人值守的 run 不能做這個決定：標記還在時 `approval-line` 不印這一行，`run --accept-report` 也拒絕；雲端 session 也一樣。workflow 引擎跑的一輪沒有紀錄，不能用這條路。紀錄留在做 verify 的那個 clone，換一個 clone 就沒有；run 過期（〈什麼時候可以〉第 2 項）也一樣要再跑一輪。repo 的設定把合併留給人時（`.claude/.idd/repo.json` 的 `auto_merge`，#460），`run --accept-report` 一樣不合併：由人自己合併，或先改設定。

結果的 `merged_by_decision` 多一欄 `without_cross_model`（探測那一行），squash 訊息寫 `No cross-model reviewer took part in that verify`，交給 `/idd-close` 的指示請它在 `### Verification` 寫明。

## push 的結果不明（rest 的 direct-commit，#583）

`git push` 以非零結束不等於遠端拒絕：連線可能在遠端收下 commit 之後才斷。close stage 這時重讀 `origin` 的預設 branch：有那個 commit 就照推成功往下走；沒有才記成拒絕（`push_attempted` 是 `"refused"`）；讀不到就停下，`push_attempted` 留著 `true`，不結案、也不再推。

rest run 的 direct-commit 以 `"push_attempted": true` 停下時：

1. 等 60 秒，把 5c.1 的區塊再跑一次，只重跑一次。它先讀 `origin`：commit 在就回 `pushed`，接著結案；不在才重新檢查並推。
2. 仍然是 `true`：到 Phase 6，`Stopped:` 寫它的 reason，不列成「沒有推」。清理的 `reset` 會自己留下結果檔與這一張的 run 紀錄，`record` 照做，資料夾本來就留著；總報告在這一張底下寫出 push 的結果不明與怎麼接。
3. 之後 `origin` 讀得到時，在那個資料夾裡再跑一次 `close-stage.py run --cwd <資料夾> --repo <repo> --issue <N>`：rest run 還在進行時帶它的 token，已經 report 結束就不帶。回 `pushed` 就 `/idd-close`。這件事結清之前，`init` 在那個資料夾裡不寫新的紀錄。
