# 對同一個 commit 再跑一次 close stage（#517、#576、#811）

`/idd-all` 停在 close stage 時，verify 報告、PR 與 commit 都還在。只要 commit 沒變，可以只再跑 Phase 5c，不必再花一輪 verify。`close-stage.py run` 每一次都把每一道檢查重新跑過（從 GitHub 與 git 讀），沒有任何一道因為上次過了就略過。

## 什麼時候可以

全部成立（封閉列舉，不得依性質相似類推）：

1. 這次 run 指名 issue（不是 rest run 的一張），不帶 `--review`、`--in-chain`，也沒有 merge 或 push 過。Phase 6 的 `reset --keep-stopped yes` 只替這種 run 留下 run-state 與結果檔。下一次 `/idd-all #N` 開始時會刪掉它們。
2. run 沒有過期：從最後一輪 verify 算起不超過 24 小時；沒有停止模式的 run 另外不超過建立後 7 天（最多兩輪 verify，更久的是先前某次 run 留下的紀錄）。
3. branch 的 HEAD 就是 verify 審過的 commit。有新的 commit 就要再一輪 verify。

期限不再放寬：run 開始之後別人在 issue 或 PR 上做的事，close stage 照樣從 run 開始的時間讀起，會停；但它讀的不是全部的前提，隔得越久，「報告還對」就越不可靠。

## 怎麼跑

結果 JSON 的 `rerun` 決定要不要先有人說：

| `rerun` | 停下的原因 | 怎麼再跑 |
|---|---|---|
| `anytime` | 等到時限 check 還沒跑完（`remote_ci_pending` 列出是哪幾個）、本機閘門沒設定指令或自己出錯 | check 跑完、設定補好之後，再跑 5c.1 的區塊 |
| `person` | 這個 commit 沒過檢查（本機 `fail`、`timeout`，或遠端 check 失敗） | 只在人明說要再跑一次時，5c.1 的指令加 `--retry yes` |
| 沒有這一欄 | 停在別的一道 | 原因處理好之後再跑 5c.1 的區塊 |

人只要說「#N 的 close stage 再跑一次」。run 自己不重跑失敗的檢查：偶發失敗的測試重跑幾次總會過，那樣通過的不是證據。沒有次數上限，每一次都要人說；人說的那一次若只是等到時限而停（`anytime`），再跑不必重問，下一次失敗才用掉。`Next:` 寫成問題，例如「本機 CI 在這個 commit 上失敗了 1 次，要再跑一次嗎？」。

結果帶 `ci_attempt`（這是同一個 commit 的第幾次）與 `ci_earlier_failures`（先前每一次的結果與時間）。Phase 6 的回報寫出第幾次；`ci_earlier_failures` 不是空的時，呼叫 `/idd-close` 的指示多一句，請它在 `### Verification` 列出每一次的結果。

之後照 5c.2 到 5c.4 與 Phase 6 走完。

同一張 issue 的 close stage 一次只跑一個：另一個還在跑時，後來的那一個直接停，什麼都不寫。合併或推送之前還會重查期限，以及這段時間有沒有記下這個 commit 的 CI 失敗。

## 等遠端 check 的時間

`ci.mode` 是 `remote` 時，等 `ci.remote_wait_seconds` 秒（[`config-protocol.md`](config-protocol.md) 的 `ci` 欄位），沒設是一小時；指令帶 `--ci-timeout` 時以它為準。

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

額度用完時跑的 verify 少了跨模型那一席，close stage 不自己合併。維護者看過報告、明講沒有那一席也要合併時，照上面的順序做，差別只有核准的那一行：第 2 步的 `idd-comment` 再加 `--without-cross-model`，由 `approval-line --without-cross-model yes --cwd <那次 run 的 clone>` 印出：

```
**Merge decision**: merge verify report `<id>` of commit `<40 字元>` without the cross-model seat (its quota was used up)
```

第 3 步的指令不變。全部成立才擱置這一個缺口（封閉列舉，不得依性質相似類推）：

1. 核准的那一行以上面那一段結尾。沒有寫就停，reason 說要補的是哪一行。
2. 那個 clone 裡有 `verify-round.py check` 替這一份報告、這一個 commit 留下的紀錄，說那一席因為額度用完而沒跑（[`verify-round.md`](verify-round.md)〈只差這一席的紀錄〉）。報告自己怎麼寫不算證明。
3. `verify-gate.py` 重讀報告，除了那一席沒有別的缺口。Claude 的席位有缺、coordinator 代審（寫在 reviewers 那一行後面或報告任何地方都算）、那一席是被拒絕或派出後失敗，都照舊停。

擱置的只有「降級」這一件事，上面的其他檢查照做，包括嚴重度上限、`Rejected`、CI、別人插手。這種 run 也常超過兩輪：兩輪的上限本來就在表的第一條裡，兩個理由可以同時擱置。合併之前紀錄與核准再讀一次。

無人值守的 run 不能做這個決定：標記還在時 `approval-line` 不印這一行，`run --accept-report` 也拒絕；雲端 session 也一樣。workflow 引擎跑的一輪沒有紀錄，不能用這條路。紀錄留在做 verify 的那個 clone，換一個 clone 就沒有；run 過期（〈什麼時候可以〉第 2 項）也一樣要再跑一輪。

結果的 `merged_by_decision` 多一欄 `without_cross_model`（探測那一行），squash 訊息寫 `No cross-model reviewer took part in that verify`，交給 `/idd-close` 的指示請它在 `### Verification` 寫明。

## push 的結果不明（rest 的 direct-commit，#583）

`git push` 以非零結束不等於遠端拒絕：連線可能在遠端收下 commit 之後才斷。close stage 這時重讀 `origin` 的預設 branch：有那個 commit 就照推成功往下走；沒有才記成拒絕（`push_attempted` 是 `"refused"`）；讀不到就停下，`push_attempted` 留著 `true`，不結案、也不再推。

rest run 的 direct-commit 以 `"push_attempted": true` 停下時：

1. 等 60 秒，把 5c.1 的區塊再跑一次，只重跑一次。它先讀 `origin`：commit 在就回 `pushed`，接著結案；不在才重新檢查並推。
2. 仍然是 `true`：到 Phase 6，`Stopped:` 寫它的 reason，不列成「沒有推」。清理的 `reset` 會自己留下結果檔與這一張的 run 紀錄，`record` 照做，資料夾本來就留著；總報告在這一張底下寫出 push 的結果不明與怎麼接。
3. 之後 `origin` 讀得到時，在那個資料夾裡再跑一次 `close-stage.py run --cwd <資料夾> --repo <repo> --issue <N>`：rest run 還在進行時帶它的 token，已經 report 結束就不帶。回 `pushed` 就 `/idd-close`。這件事結清之前，`init` 在那個資料夾裡不寫新的紀錄。
