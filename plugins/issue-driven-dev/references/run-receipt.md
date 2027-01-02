# 停下也交出 PR：receipt（#903）

`/idd-all` 的 run 走 PR path 時，不論在哪裡結束，都留下一個 PR。PR 的正文裡有一段 receipt，說這次 run 停在哪裡、為什麼、等誰。這樣看手機或隔天才回來的人，不必去翻對話。規格是 capability `idd-run-receipt`；程式是 `scripts/deliver.py`，類別與文字在 `scripts/lib/receipt.py`。

## 哪一種 PR

| run 結束的地方 | PR |
|---|---|
| Phase 5 之前停下 | draft。還沒有 commit 時，branch 上放一個不改檔的 commit，因為 GitHub 不開沒有 commit 的 PR |
| Phase 5 之前停下，而 PR 已經可以 review | 改回 draft，再推 commit。雲端做不到：它維持可以 review，正文改寫成「will not merge this PR … a person decides」，rest 不會接手它 |
| Phase 5 | 一般的 PR，正文同樣有 receipt。verify 乾淨時，run 自己開成或改成的 draft 改成可以 review；人改成 draft 的不動 |
| Phase 5c 之後 | 同一個 PR；receipt 換成 close stage 的結果 |

同一張 issue 重跑，用同一條 branch 與同一個 PR，receipt 只有一份，是最新的。只帶 receipt、沒有改檔的 branch 不算既有的工作：重跑時照常從頭診斷，rest 也照樣取那一張。

## 不開 PR 的情況

封閉列舉，不得依性質相似類推。最後一行印 `Delivery withheld: <類別>`：

| 類別 | 為什麼 |
|---|---|
| `security` | 有安全漏洞，或 commit 裡有 token、私鑰。開 PR 等於告訴所有人 |
| `privacy` | commit 或 PR 的標題、正文過不了掃描。原因是 commit 時（例如 run 自己改了 `.github/`），把印出的 `doubt:` 行給人看，他同意那個 commit 之後（`run-questions.py ask --site cloud-push --subject <commit>`），同一個指令加 `--person-approved <commit>` 再跑 |
| `show-first` | 雲端的先看清單成立，而沒有人同意；或 PR 不能改成 draft，而推上去可能請 `CODEOWNERS` 的 owner review |
| `other-account` | 這條 branch 的 open PR 是別的帳號開的 |
| `closed-by-person` | 這條 branch 的 PR 被關掉而沒有合併：不重開。還要做的話，在 GitHub 重新打開它再跑 |
| `declined` | 有人回答不要：draft 也不開。沒有人回答時照樣開 draft |
| `no-write-access` | 這個帳號推不上去 |
| `replaced` | 另一個 run 接手了這張 issue |

印 `→ Delivery: none` 的：`not-started`、`parking-lot`、`meeting`、`direct-commit`、`in-chain`。這些 run 沒有東西要交，或由別人開 PR。

那一行說 `on origin already` 時，branch 先前已經推過，那些 commit 已經公開：刪掉 branch 也收不回來，裡面有 token 就要換掉它。

停在安全漏洞時 branch 記成 withheld（`branch.<B>.iddwithheld`；雲端的 publish gate 有疑慮時也記），之後的停下也不推。本機的掃描不記，下一次停下再掃一次。

## GitHub 沒有接受時

最後一行是 `Delivery pending:`，以 5 結束。要交的內容記在 clone 的 `.claude/.idd/state/idd-all-delivery-<N>.json`（git 會忽略它）。用 `deliver.py retry --cwd … --repo … --issue …` 再送（rest 的要加 `--rest-token <那個 run 的 token>`，`record` 之後也可以）；下一次停下也會再送。送出之後沒收到回答時，它先找那條 branch 有沒有 open PR，不會直接再開一個。repo 不支援 draft 時也是 `pending`：它不改開一般的 PR，因為那看起來像可以合併。

## receipt 的格式

在 `<!-- idd:receipt -->` 與 `<!-- /idd:receipt -->` 之間：給人看的幾行、這次 run 的問題（`run-questions.py report --format pr`；正文別處已經列出時省略），以及一個 `json` 區塊。`deliver.py read` 讀出它。

| 欄位 | 值 |
|---|---|
| `schema` | `idd-receipt/1` |
| `issue`、`code_repo`、`branch`、`commit`、`run_id` | 哪一張 issue、程式在哪個 repo、哪一條 branch、寫下時的 commit |
| `at` | 寫下的時間；Phase 5 寫的是那個 commit 的時間，同一個狀態再跑一次文字才會相同 |
| `stage`、`reason`、`outcome` | 停在哪一步（由呼叫的人給，不從類別猜）、類別、`waiting`／`running`／`done` |
| `not_done`、`needs`、`next` | 還沒做的步驟、等誰（`person`、`retry`、`nothing`）、下一步 |
| `verify` | 最新一輪 verify 的狀態與它審的 commit |
| `changes`、`uncommitted`、`draft` | 有沒有改檔、那個資料夾有沒有沒 commit 的改動、GitHub 上是不是 draft |
| `drafted` | run 怎麼讓它成為 draft：`opened`，或 GitHub 那個事件的 id；人改的與不是 draft 的是 `null`。之後的 run 只有在它還是最新的事件時才改成可以 review |
| `workboard` | 有給 `--workboard-item` 與 `--workboard-revision` 時才有，否則 `null` |

`reason` 一律是類別，不抄錯誤訊息、檔案路徑或報告的文字。類別的清單與每一個的意思在 `scripts/lib/receipt.py`，那是唯一的正本。

## 讀的人要知道

- **receipt 是說明，不是證據。** IDD 的閘門不靠它放行任何東西；唯一讀它的地方是決定 draft 能不能改成可以 review；合併只看 verify 的報告、CI 與 close stage。任何人都能在自己的 PR 貼一段一樣的文字，所以讀它的程式要先看 PR 是誰開的。
- **掃描找的是 token、私鑰、email、本機路徑這類文字，找不到程式裡的漏洞。** 停下的 run 推出去的 commit 可能沒有 verify 過，雲端的 run 在 implement 做完、verify 之前就刻意推過一次，repo 是公開的話，所有人都看得到。verify 發現漏洞之後才停的，不再推任何東西，已經推過的由那一行說明。
- draft 改成可以 review 需要 GraphQL。雲端 session 沒有，所以那裡的 draft 由人在 GitHub 按 Ready for review。
- PR 用不會關掉 issue 的寫法（`Refs #N`）提到 issue。
