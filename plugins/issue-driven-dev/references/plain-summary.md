# 白話摘要：最上面 3 到 5 行給人看，原文收在下面（#352）

issue 正文、Diagnosis 與 verify 報告越寫越長，人讀不到重點。所以這三種文字的最上面固定有一段白話摘要，其餘內容一個字都不刪，收進摘要下面的 `<details>`：人讀摘要，agent 照樣讀得到全文。規格在 capability `plain-summary`。

**只有這三種（封閉列舉，不得依性質相似類推）**：`idd-issue` 建立的 issue 正文、`idd-diagnose` 的 Diagnosis、`idd-verify` 的報告。討論 issue（`/idd-issue last`）、Epic、tracking issue 的短正文、follow-up issue、Implementation Complete、Closing Summary 照舊。已經貼出的內容不改寫。

## 摘要怎麼寫

- 3 到 5 行清單，每行一個粗體標籤加一兩句話。先說結論，再說要人做的事。
- 寫給沒看過程式的人：不寫檔名、行號、函式名，除非那就是人要動手的地方。用白話，不自創名詞。
- 「要你做的事」一定要有；沒有就寫「沒有」。「怎麼算完成」在來源沒有說的時候整行不寫，不替使用者編。
- 只說下面的內容裡有的事，數字也要一致。摘要不取代下面的內容：那裡不因為有了摘要就刪減或改短。
- 語言跟著內容。英文的寫法見下表，標題與收合的名稱只有表裡這兩種。

| | 標題 | 標籤 | 收合的名稱 |
|---|---|---|---|
| issue 正文 | `## 摘要`（`## Summary`） | 問題、要的結果、怎麼算完成、要你做的事（Problem、Wanted、Done when、What you need to do） | 原文與細節（Original text and details） |
| Diagnosis | `### 摘要`（`### Summary`） | 原因（feature、refactor、docs 與 meeting 寫「現況」）、做法、風險、要你做的事（Cause 或 Now、Approach、Risk、What you need to do） | 完整診斷（Full diagnosis） |
| verify 報告 | `### 摘要`（`### Summary`） | 結果、還要修的、要你做的事（Result、Still to fix、What you need to do） | 審查細節（Review details） |

## 收合怎麼寫

```markdown
<details>
<summary>原文與細節</summary>

…原本的各節，標題與順序不變…

</details>
```

- `<details>` 與 `<summary>…</summary>` 各自一行，兩行之間不空行，`<summary>` 裡不放別的標籤。`</summary>` 之後、`</details>` 之前與之後各空一行。少了空行，GitHub 不會把下一行當成 markdown，標題就不見了。`idd-update`（`scripts/lib/current_status_splice.py`）也只認得這個寫法。
- issue 正文的收合區塊裡不再放 `<details>` 或其他 HTML：那樣 `idd-update` 不會更新 Current Status。Diagnosis 與 verify 報告可以放。

## 哪些留在收合外面

| | 收合之前 | 收合之後 |
|---|---|---|
| issue 正文 | `> Tracking primary` 與 `> Blocked by`（在摘要之前） | 之後才加的都接在這裡：附件、`### Clarity Surface`、`### Linked-Context Siblings Filed`、`## Current Status` |
| Diagnosis | 診斷完成的註解（標題下一行，由 script 寫） | `### Sister Concerns Filed`、`### Recommended Agent`、`### Proposed Corrections` |
| verify 報告 | Engine、Aggregate、Reviewed、覆蓋率：gate 讀不到收合裡的判定行 | `### Process Gaps`、`### Proposed Corrections`，以及程式接上的 `### Rounds so far` |

- 接在 `</details>` 後面的東西，前面都先空一行。
- Diagnosis 的 `### Vagueness Pre-check` 與 `#### Layer V Deferred Record` 在收合裡面：Step 3.4 用 `scripts/lib/diagnosis_fold.py` 放進去。
- verify 報告涵蓋好幾張 issue 時，`### Proposed Corrections` 在各張 issue 自己的那一節，跟著收合；`open-corrections.py` 照樣讀得到。

## verify 報告的摘要不能用的字

`scripts/verify-gate.py` 讀整份報告的每一行，包括摘要。下面的字會被它當成第二個判定、表格外的 finding，或降級的 verify：

- 摘要的標籤與每一行的開頭不用：「結論」「判定」、`Verdict`、`PASS`、`FAIL`、`CONDITIONAL`、`Blocking`、`In-scope fix`、`Follow-up`、`Rejected`、`Needs decision`。用表裡的標籤就不會碰到。
- 摘要的任何地方都不寫 `Process Gaps` 或 `cross-model pass incomplete`；少了誰的審查寫在 `### Process Gaps`，摘要用白話說「有一位審查者沒有交出結果」。
- 件數與判定行、Findings 表一致。

## 之後修改時（`/idd-edit --correct`）

- 「摘要」那一節到下一個標題為止，包含 `<details>` 與 `<summary>` 那兩行；收合裡的最後一節包含 `</details>` 那一行。改這兩節時，新文字要原樣保留那幾行，否則 `compose-correction` 以 6 結束，什麼都不寫。
- 改了收合裡的內容，就再看一次摘要還對不對；不對就一起改。沒有程式檢查兩者說的是不是同一件事。
