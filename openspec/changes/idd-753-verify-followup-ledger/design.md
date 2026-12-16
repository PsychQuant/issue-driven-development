## Context

`idd-verify` Step 5b 把 Follow-up 類的發現照 IC_R011 開成 issue，並另貼一則以 `### Follow-up Findings Filed (v2.72.0+ #148)` 開頭的留言記下開了哪幾張。這則留言每一輪各貼一則，下一輪不讀它。

讀這則留言的只有三處：`idd-verify` 自己的 external-writes 收集器（以標題前綴比對，從標題那一行收到下一個標題或留言結尾）、`references/ic-r011-checkpoint.md` 的格式表、`scripts/tests/verify-external-writes/test.sh`（比對 SKILL.md 裡 `**Audit trail target**` 的宣告）。

`/idd-all` 的 close stage 用 `scripts/lib/intent.py` 的 `check_others` 判斷 run 開始後有沒有別人插手。它跳過目前帳號自己的留言與 bot 的留言；其他帳號的留言只要建立時間或修改時間晚於 run 的起點，run 就停在 verified。帶 `<!-- idd:dashboard -->` 的留言另有一條豁免。所以就地改寫**別的帳號**貼的留言會讓 run 停下，改寫自己帳號貼的不會。

#753 的討論已經定案的事項記在該 issue 的 Diagnosis 與兩則 Decision 留言；本文件只記實作時才定下的選擇。

## Goals / Non-Goals

**Goals:**

- 同一張 issue 的第二輪以後，已經開過 issue 的發現不再開第二張。
- 被驗證的 issue 上有一則留言，列出每個 follow-up 發現對到哪張 issue、第一次與最近一次出現在哪一輪。
- 找留言、解析、發編號、算出新內容這些步驟由 script 做，結果可以用測試固定下來。

**Non-Goals:**

- 不另開總集（tracker）issue；對照表放在被驗證的 issue 上。
- 不把 Blocking、In-scope fix、Rejected 的發現收進對照表；它們留在 verify 報告裡。
- 不自動判斷兩個發現是否相同；那是協調者的判斷，script 只接收結果。
- 不在 follow-up issue 上留言說「這一輪又出現了」。
- 不顯示 follow-up issue 目前是開著還是關了。
- 不改 `check_others`、不為對照表新增豁免。
- 不改 `idd-close`、`idd-list`、`idd-all`。
- 不回頭改寫既有的、沒有標記的留言。

## Decisions

### 資料放在第一行的 HTML 註解，表格只給人看

留言第一行是 `<!-- idd:followup-ledger v1 <JSON> -->`，JSON 是單行；第二行起是標題與表格。script 只讀第一行的 JSON，不解析表格。

理由：表格的「發現」欄是 reviewer 寫的自由文字，可能含 `|` 與換行，解析表格不可靠。資料放在標題之前，external-writes 收集器從標題那一行開始收，不會把 JSON 一起送進 reviewer 的 context。JSON 裡的 `<`、`>`、`&`、`@` 一律寫成 `\u003c`、`\u003e`、`\u0026`、`\u0040`，所以註解不會被內容提前結束，標題裡的 `@State` 也不會被 `gh-egress.sh` 的 mention 閘門當成提及而整則拒絕；表格裡的 `@` 因為同一個理由顯示成全形 `＠`。

考慮過：只存表格、每輪解析它。少一份重複資料，但人手動改過表格就可能解析錯，而且錯了不會有任何訊息。

### 現行對照表是有寫入權的帳號貼的最新一則

條件有三個，都要成立：留言的第一個非空行以 `<!-- idd:followup-ledger v1 ` 開頭；`author_association` 是 `OWNER`、`MEMBER` 或 `COLLABORATOR`；在符合前兩項的留言裡建立時間最晚。

理由：公開 repo 上任何人都能貼一則帶標記的留言，所以要看作者；信任的範圍是 `OWNER`、`MEMBER`、`COLLABORATOR`，與 external-writes 收集器相同，但不含收集器另外收的 bot。取最新一則而不是最早一則，是因為下一項決定會在帳號不同時另貼一則。dashboard 留言取最早一則，那裡沒有「換帳號就另貼」的情況。

### 只就地改寫自己帳號貼的對照表

`apply` 回報 `action`：現行對照表的作者就是目前登入的 `gh` 帳號時是 `edit`，其餘（沒有對照表、或作者是別的帳號）是 `create`。`create` 時新留言帶著所有既有的列，舊的那一則不動。

理由：`check_others` 會因為別的帳號的留言被修改而停下 run（見 Context）。另一個做法是在 `check_others` 為對照表加一條像 dashboard 那樣的豁免；那會放寬合併閘門裡「別人有沒有插手」的判斷，而這裡只要不去改別人的留言就不需要它。代價是換帳號跑 verify 時會多一則留言與一次通知。

### 輪次綁 verify 報告的留言 id

資料裡的 `rounds` 是一個清單，每一項記一份 verify 報告的留言 id。`apply` 收到的 `--report-id` 已經在清單裡時沿用那一輪的編號，不新增一輪。新增的列以 follow-up issue 的號碼去重；沒有開 issue 的列（略過 (a)）以同一輪內完全相同的標題去重。

理由：同一輪的 Step 5b 可能因為中斷而重跑。輪次若用「這是第幾次寫入」來數，重跑一次就多一輪，「最近出現」那一欄就不準。

### 沒有標記的舊留言每一輪都匯入

每一輪 `apply` 都掃有寫入權的帳號貼的、以 `### Follow-up Findings Filed` 開頭而沒有標記的留言，把其中 `Filed:` 與 `filed as` 後面的 issue 號碼取出來；還不在對照表裡的號碼各新增一列。以 issue 號碼去重，所以重複匯入不會多出列。

理由：只在第一次匯入的話，對照表讀不到的那一輪（見下一項）退回舊做法貼出來的留言就永遠進不了對照表。匯入的列的標題來自 `--titles` 檔（issue 號碼對標題），由 skill 用 `gh` 取得；沒有給就留空，表格那一格只顯示 issue 號碼。

這一輪的發現對到 `legacy` 裡的 issue 時，那一列還沒有編號，不能寫進 `matched`；寫進 `new`、帶那張 issue 的號碼，`apply` 先匯入再處理 `new`，所以只會更新那一列的最近出現輪次。

只匯入以標題開頭的獨立留言。更早的版本把這一節寫在 verify 報告裡面，不收：報告的內文會引用別的留言與規格，從中取號碼會把引用也當成開過的 issue。

### 對照表讀不到時退回原本的做法

`read` 或 `apply` 回 `error`（`gh` 失敗、第一行的 JSON 讀不懂、算出來的留言超過 60000 字元）時，`idd-verify` 照改動前的做法：把這一輪每個 Follow-up 發現都當成新的來開 issue，另貼一則沒有標記的 `### Follow-up Findings Filed` 留言，並在 verify 的輸出寫明對照表沒有更新與原因。

理由：對照表是為了少開重複的 issue，它壞掉時不該擋住 verify 的判定，也不該讓發現沒有 issue。代價是壞掉期間每一輪都可能重複開；輸出裡那一行讓人知道要去修。

### cluster 的共通發現收進號碼最小的那張 issue

多張 issue 共用一份報告時，對應之前先讀**每一張**被驗證的 issue 的對照表，在全部的列裡找相同的發現。新的列寫進該發現所屬那一節的 issue；不屬於任何一節的，寫進號碼（以數值比較）最小的那一張。

理由：「第一張」不是穩定的：PR mode 的清單是字串排序（`#10` 排在 `#9` 前面），本機 cluster 照引數順序，PR 的 Refs 也可能在兩輪之間改變。先讀全部再對應，就算收的地方變了也不會重複開。

## Implementation Contract

**`scripts/followup-ledger.py read --repo <owner/repo> --issue <N> [--comments <file>] [--me <login>]`**

- 印一行 JSON：`{"status", "comment_id", "author", "editable", "rounds", "rows", "legacy", "reason"}`。
- `status` 是 `found`、`none`、`error` 三者之一；結束碼依序是 0、0、3；引數錯誤是 64。
- `rows` 的每一項：`{"id": "F3", "issue": 780, "title": "...", "first": 1, "last": 2, "outcome": "filed"}`。`issue` 可以是 `null`（沒有開 issue 的列）。
- `legacy` 是舊留言裡有、而 `rows` 裡沒有的 issue 號碼，由小到大。
- `--comments` 給一個 REST 回傳格式的留言陣列檔時不呼叫 `gh`（測試用）；`--me` 同理取代 `gh api user`。

**`scripts/followup-ledger.py apply --repo <owner/repo> --issue <N> --report-id <id> --decisions <file> --out <file> [--titles <file>] [--comments <file>] [--me <login>]`**

- `--decisions` 檔：`{"matched": ["F1", "F3"], "new": [{"title": "...", "issue": 801, "outcome": "filed"}], "bypass": null}`。`outcome` 是 `filed`、`skipped-a`、`parked-b`、`parked-c` 四者之一；`skipped-a` 的 `issue` 必須是 `null`，其餘三種必須是正整數。`bypass` 是 `null`、`env-skip`、`unattended-skip` 三者之一。
- 把新的留言全文寫進 `--out`，印一行 JSON：`{"status": "ok", "action": "create"|"edit", "comment_id", "round", "assigned": [{"id", "issue"}], "imported": [issue 號碼], "reason"}`。成功是 0；`error` 是 3，這時不寫 `--out`。
- `matched` 裡有不存在的編號、`outcome` 與 `issue` 不相符、JSON 讀不懂，都是 `error`。
- 它不呼叫任何會寫入 GitHub 的指令。

**留言的樣子**（`apply` 寫進 `--out` 的內容）：

```markdown
<!-- idd:followup-ledger v1 {"rounds":[{"r":1,"report":7717807400}],"rows":[…]} -->
### Follow-up Findings Filed (v2.72.0+ #148)

| ID | Finding | Issue | First | Last |
|---|---|---|---|---|
| F1 | <標題> | #778 | R1 | R2 |

Rounds: R1 = comment 7717807400 · R2 = comment 7724000001

Latest round (R2):
Filed: #801
Already tracked: F1 (#778)
```

- 最新一輪的稽核行照 `references/ic-r011-checkpoint.md` 4.2 的字面；這一輪沒有新開的 issue 時寫 `(none surfaced)`。`Already tracked:` 只在這一輪有對到既有的列時出現。較早幾輪的稽核行不保留。
- 表格的「Finding」欄把 `|` 寫成 `\|`、換行換成空白、超過 120 個字元時截斷並加 `…`。

**`idd-verify` Step 5b**：依序是讀每一張被驗證的 issue 的對照表、協調者對應、只為新的發現開 issue、對每一張有變動的 issue 跑 `apply`、依 `action` 以 `gh-egress.sh comment`（`create`）或 `gh-egress.sh edit-comment`（`edit`）貼出 `--out` 的內容。這一輪沒有 Follow-up 發現時：有對照表的 issue 仍然重寫（記下這一輪、稽核行寫 `(none surfaced)`），沒有對照表也沒有可匯入的舊留言的 issue 不貼任何留言。

**驗收**：`scripts/tests/followup-ledger/test.sh` 全部通過，其中每個 Example 有一項帶 `spec-example: verify-followup-ledger / <標題>` 標記的檢查；`scripts/tests/verify-external-writes/test.sh` 維持通過；`scripts/run-all-tests.sh` 的 81 組中 80 組通過，`followup-ledger` 在其中。未通過的 `close-stage` 只有 `rest-*` 的鎖時序檢查失敗，記錄在 #757（2026-12-16 經維護者同意，原條件是全套通過；實測見 tasks 5.2）。

**範圍外**：`check_others` 與其他合併閘門的程式不改；external-writes 收集器的 `EW_SECTIONS` 不改。

## Risks / Trade-offs

- [協調者把兩個不同的發現判成相同，新的問題就沒有 issue] → 規則是拿不準就當成新的；對到的列寫在最新一輪的 `Already tracked:`，人看得到對到了哪一列。
- [對照表超過 GitHub 留言的長度上限（65536 字元）] → `apply` 在 60000 字元時回 `error`，照「對照表讀不到時退回原本的做法」處理。以每列約 250 字元估計，上限約 240 列。
- [換帳號之後 issue 上有兩則帶標記的留言，external-writes 收集器兩則都會收] → 內容重複但不會錯；現行那一則以最新為準。
- [有寫入權的人手動改壞第一行的 JSON] → `read` 回 `error`，退回原本的做法，verify 的輸出說明原因。
- [`check_others` 對自己帳號留言的處理日後改變] → 測試直接呼叫 `check_others`，確認自己帳號在 run 開始前貼、run 期間改寫的對照表不會讓它停下；它改了，這項測試會失敗。
