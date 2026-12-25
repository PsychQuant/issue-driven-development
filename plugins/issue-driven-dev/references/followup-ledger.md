# Follow-up 對照表：先記再開（#768）

`idd-verify` Step 5b 的補充。Step 5b 寫順序與指令，這裡寫 pending 列的規則。機械的部分在 `scripts/followup-ledger.py`，規格是 capability `verify-followup-ledger`。

## 為什麼先記再開

建立 follow-up issue 與貼出對照表是兩次寫入。先建立、後記錄時，在兩者之間中斷（issue 已建立但回應沒收到，或已經拿到號碼但還沒貼出對照表），重跑看不到那一張 issue，會再開一張。所以順序反過來：先在對照表記一列「這一筆要開 issue」，貼出去，才建立 issue；issue 的正文帶著那一列的鍵，之後靠鍵對回來。

## 順序

每一張被驗證的 issue 各做一次。只有這四步，順序不能換：

1. **記下。** decisions 裡，要建立 issue 的 finding 寫成 pending：新的 finding 在 `new` 寫 `"issue": null, "outcome": "pending"`（不寫 `reason`）；對到一列沒有 issue 的既有列（`skipped-a`、`not-filed`）的，把那一列的編號寫進 `"pending": ["F2"]`。跑 `apply`，把它寫出的留言貼出去。
2. **建立。** 對照表貼成功之後才建立 issue。`apply` 印出的 `pending` 列出每一列的 `marker`（`<!-- idd:followup-key v1 <被驗證的 issue 號>-<列編號> -->`）；把它原樣、獨立一行放在那一張 issue 正文的最後。一列一張 issue、一個 `marker`。
3. **補上號碼。** 在同一份 decisions 加上結果（見下一節），用同一個 `--report-id` 再跑一次 `apply`，再貼一次。第一步寫的 `new` 與 `pending` 留著不必刪：同一輪、同一個 `key` 的 `new` 會認回原本那一列，`pending` 對已經有 issue 的列沒有作用。結果只寫在 `filed` 或 `not_filed`，先前略過、現在要開的寫進 `pending`，沒開的原因改在 `retitle`，不要改 `new` 的那一筆：`new` 不改既有的列，寫在那裡的號碼、結果或原因不會被採用，`apply` 的 `reason` 會以 `not taken from new` 開頭指出是哪一列、該寫進哪裡，結束碼仍是 0（#895）。
4. **沒有要建立的 issue 時**（全部對到既有的列、略過，或沒有 `Follow-up` finding）只有第 1 步，跑一次 `apply`、貼一次。

第 1 步的 `apply` 失敗，或對照表貼不出去：不建立任何 issue。這一張 issue 的 finding 留在報告裡，在輸出寫 `⚠`。

## pending 列怎麼結束

一列 pending 只有這三種結束方式，不得依性質相似類推第四種：

| 發生的事 | decisions 怎麼寫 | 那一列變成 |
| --- | --- | --- |
| issue 建立成功，拿到號碼；或之後用 `pending` 指令找到唯一一張帶鍵的 issue | `"filed": [{"id": "F5", "issue": 801}]`（帶 `parking-lot` 開出的加上 `"outcome": "parked-b"` 或 `"parked-c"`） | 有 issue 的列。記成「記下它的那一輪」開的，所以隔了幾輪才找回來的不會多一行 `Filed:` |
| 建立的指令在送出前就失敗，確定沒有建立任何東西（例如 `gh-egress.sh` 拒絕這份內容） | `"not_filed": {"F5": "<那個指令印出的那一行>"}` | `not-filed`，帶原因。下一輪再出現時重新進 checkpoint |
| 人核對之後確認那一張 issue 從來沒有建立 | 同上，`reason` 寫誰在什麼時候核對的 | 同上 |

除此之外那一列留著 pending。特別是：指令送出了但沒有收到結果（逾時、連線中斷、session 被打斷）時，什麼都不寫。

## 重跑時：`pending` 指令

`read` 回的列裡有 `outcome` 是 `pending` 的，表示上一次在第 1 步與第 3 步之間中斷。先跑：

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/followup-ledger.py" pending --repo '<owner/repo>' --issue '<N>'
```

它先取 repo 在 GitHub 上的現行名稱（改名之後用舊名稱搜尋會安靜地回零筆，#683），再對每一列 pending 搜尋正文帶著它的 `marker` 的 issue，已關閉的也查。搜尋是分詞比對，所以每一筆結果都回到正文確認：有一行恰好就是那個 `marker` 才算。pull request、被驗證的 issue 自己、作者沒有寫入權的 issue（與對照表同一套判定，#771）不算。

`found` 只有這四種，各自的做法是固定的：

| `found` | 意思 | 做法 |
| --- | --- | --- |
| `one` | 恰好一張 issue 帶著這個鍵 | 不建立新的。把 `issues` 裡那個號碼寫進 `filed`（上表第一列） |
| `none` | 搜尋有回答，沒有 issue 帶著這個鍵 | 不建立。那一列留著 pending，輸出寫 `⚠` |
| `many` | 兩張以上帶著這個鍵 | 不建立。那一列留著 pending，輸出寫 `⚠`，列出 `issues` |
| `unknown` | 搜尋失敗、結果不完整或超過一頁、現行名稱讀不到，或某一筆結果的作者權限查不到 | 不建立。那一列留著 pending，輸出寫 `⚠` 與 `reason` |

`none` 不是「沒開過」：GitHub 的搜尋對剛建立的 issue 有延遲，而且「查不到」與「上一次的寫入結果不明」分不出來。所以 `none` 與 `unknown` 的做法相同，下一輪會再查一次；查到 `one` 就自己補回來。一直是 `none` 的，要人去看（那一張 issue 可能從來沒有建立），人確認之後照上一節第三列寫 `not_filed`。

`⚠` 那一行寫 `⚠ #<N> 的 <F 編號> 等人核對：<reason>`。停下的只有那一列：同一輪其他的 finding 照常處理。這一輪有 finding 對到一列 pending 時，它不進 checkpoint，也不寫進 `new`；它這一輪又出現，寫進 `matched`。

## `keys`：報告重跑時認回對到的列

`new` 的列靠自己的 `key` 認回來。對到既有列或 `legacy` 的 finding 沒有自己的列，所以另外在 decisions 的 `keys` 記下它對到哪裡：

```json
{"keys": {"3": "F1", "6": 778}}
```

鍵是 finding 在報告 Findings 表裡的編號，值是它對到的列編號，或它對到的 `legacy` issue 號。`apply` 把它記在那一輪的 `seen` 裡。同一份報告從頭重跑時（`read` 回的 `rounds` 裡已經有這個 `<REPORT_ID>`），那一輪 `seen` 裡有這個 `key` 的 finding 就是上一次對到的那一列，不必再判斷：列的標題後來改過也一樣。同一個 `key` 不能改對到別的列，也不能同時、或在同一份報告重跑時改成 `new` 的 `key`，`apply` 會拒絕。

## 沒有做的

- 兩個 session 同時對同一張被驗證的 issue 跑 Step 5b 的互斥（維護者 2026-12-17：很少見，加鎖的成本不值得）。

## 對照表讀不出來時

`read` 的結束碼不是 0 時，一張 follow-up issue 都不開，也不貼留言；finding 留在 verify 報告裡，等對照表修好再對同一份報告重跑 Step 5b（維護者 2026-12-19 的決定）。重複開的 issue 要人去清，而發現還在報告裡，不會遺失。所以沒有「先建立 issue、沒有先記下一列」的情況。以前的 verify 貼過的不帶標記的留言仍然認得：裡面的 issue 列在 `legacy`，對照表讀得到時照樣比對、收進表裡。
