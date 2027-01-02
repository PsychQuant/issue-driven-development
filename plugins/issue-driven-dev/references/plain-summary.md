# 白話摘要：最上面 3 到 5 行給人看，原文收在下面（#352）

issue 正文、Diagnosis 與 verify 報告越寫越長，人讀不到重點。所以這三種文字的最上面固定有一段白話摘要，其餘內容一個字都不刪，收進摘要下面的 `<details>`：人讀摘要，agent 照樣讀得到全文。規格在 capability `plain-summary`。

**只有這三種（封閉列舉，不得依性質相似類推）**：`idd-issue` 建立的 issue 正文、`idd-diagnose` 的 Diagnosis、`idd-verify` 的報告。討論 issue（`/idd-issue last`）、Epic、tracking issue 的短正文、follow-up issue、Implementation Complete、Closing Summary 照舊。已經貼出的內容不改寫。

## 摘要怎麼寫

- 3 到 5 行清單，每行一個粗體標籤加一兩句話。先說結論，再說要人做的事。
- 寫給沒看過程式的人：不寫檔名、行號、函式名，除非那就是人要動手的地方。用白話，不自創名詞。
- 「要你做的事」一定要有；沒有就寫「沒有」（英文寫 `Nothing`）。草擬時手上有還沒回答的問題也算要人做的事；已經寫成 `### Clarity Surface` 一列的不自己寫，那一句由程式加（見下面「後面的步驟加了要人做的事」）。「怎麼算完成」在來源沒有說的時候整行不寫，不替使用者編。
- 除了「要你做的事」，只說下面的內容裡有的事，數字也要一致。摘要不取代下面的內容：那裡不因為有了摘要就刪減或改短。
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

- `<details>` 與 `<summary>…</summary>` 各自一行，兩行之間不空行，`<summary>` 裡不放別的標籤。`</summary>` 之後、`</details>` 之前與之後各空一行。少了 `</summary>` 之後的空行，GitHub 不會把下一行當成 markdown，標題就不見了。
- 找收合的程式只有一支：`scripts/lib/current_status_splice.py` 的 `folds`，用釘版的 Markdown parser，所以程式碼裡的標籤不算。`</details>` 之前少了空行它照樣認得；其他地方不同就不認得，`idd-update` 也就不更新 Current Status。
- issue 正文的收合區塊裡不再放 `<details>` 或其他 HTML：那樣 `idd-update` 不會更新 Current Status。Diagnosis 與 verify 報告可以放，每個 `<details>` 都要有自己的 `</details>`。
- 討論串貼文的引用（`/idd-issue --from-discussion` 的 `## Provenance`）一律放在 `</details>` 下面，不管裡面有什麼：那是別人寫的字，裡面的 `</details>` 會提早結束收合。其他逐字引用的原文有 HTML 時也放在那裡，自成一節。引用一個字都不改，所以優先於上一條；有 HTML 的那張 issue，Current Status 照舊要人處理。

## 哪些留在收合外面

| | 收合之前 | 收合之後 |
|---|---|---|
| issue 正文 | `> Tracking primary` 與 `> Blocked by`（在摘要之前） | 討論串貼文的 `## Provenance`；之後才加的都接在這裡：附件、`### Clarity Surface`、`### Linked-Context Siblings Filed`、`## Current Status` |
| Diagnosis | 診斷完成的註解（標題下一行，由 script 寫） | `### Sister Concerns Filed`、`### Recommended Agent`、`### Proposed Corrections` |
| verify 報告 | Engine、Aggregate、Reviewed、覆蓋率：gate 讀不到收合裡的判定行 | `### Process Gaps`、`### Proposed Corrections`，以及程式接上的 `### Rounds so far` |

- 接在 `</details>` 後面的東西，前面都先空一行。
- Diagnosis 的 `### Vagueness Pre-check` 與 `#### Layer V Deferred Record` 在收合裡面：Step 3.4 用 `scripts/lib/summary_fold.py put` 放進去。
- 例外：`/idd-all-chain` 的 `### Chain pre-flight` 接在前 50 行裡第一個 `---` 的上面，找不到就放在正文最上面，所以它可能在摘要之上，也可能在收合裡。
- verify 報告涵蓋好幾張 issue 時，`### Proposed Corrections` 在各張 issue 自己的那一節，跟著收合；`open-corrections.py` 照樣讀得到。

## 後面的步驟加了要人做的事

摘要寫好之後才加上要人做的事，同一次寫入就改「要你做的事」那一行：新的一句放在最前面，原本寫「沒有」就換掉。只有這三處（封閉列舉，不得依性質相似類推）：

| 加上的內容 | 誰改摘要 |
|---|---|
| issue 正文的 `### Clarity Surface` 有還沒回答的列，包括 `/idd-issue` Step 4.6 的 placeholder，以及 `--multi-finding` 草擬時就寫好的列 | `scripts/clarity-rows.py summary`；每一列都有答案之後，`apply` 把那一句拿掉 |
| Diagnosis 的 `#### Layer V Deferred Record` | `scripts/lib/summary_fold.py put` |
| 無人值守時 Diagnosis 的 `### Proposed Corrections` | `scripts/lib/summary_fold.py todo` |

沒有摘要的舊文字不會多出摘要。有收合而找不到那一行時（例如冒號寫在粗體裡），摘要不動，程式在 stderr 說一行，要加的內容照樣加上；答完之後拿不掉那一句時也說一行。

不涵蓋：無人值守的 `idd-diagnose` Step 4 取了預設決策、而 Diagnosis 已經貼出時，`#### Choice Default Record` 是另一則 comment，摘要不提；`/idd-all` 最後的報告會列出來。

## verify 報告的摘要不能用的字

`scripts/verify-gate.py` 讀整份報告的每一行，包括摘要。所以規則只有一條：摘要不用 gate 會讀的字。用表裡的標籤，件數寫在句子中間，而且和判定行、Findings 表一致，就不會碰到。下面是例子，不是全部；哪些字算，以 `verify-gate.py` 與 `scripts/lib/quotaseat.py` 為準。

- 標籤與每一行的開頭：「結論」「判定」、`Verdict`、`PASS`、`FAIL`、`CONDITIONAL`、`Blocking`、`In-scope fix`、`Follow-up`、`Rejected`、`Needs decision`，以及 `N / M requirements addressed`。gate 會看到第二個判定、表格外的 finding 或第二行覆蓋率；它因此讀不出報告時，`verify-round.py check` 不讓那份報告貼出。
- 任何地方：`Process Gaps`、`cross-model pass incomplete`、`N / M reviewers`，以及說某位審查者失敗、沒有交出結果或有人代審的字，例如 `coordinator`、`self review`、`stand in`、`the seat failed`、「代審」「自審」。這些擋不下來：這一輪會算成降級，或者 gate 不再認得「只少跨模型那一席」，使用者已經同意的合併會停下來。少了誰的審查寫在 `### Process Gaps`，摘要只寫「有一位審查者沒有交出結果」，英文寫 `One review is missing.`。

## 之後修改時（`/idd-edit --correct`）

- 「摘要」那一節到下一個標題為止，包含 `<details>` 與 `<summary>` 那兩行；收合裡的最後一節包含 `</details>` 那一行。改這兩節時，新文字要原樣保留那幾行。
- 程式只擋一部分：新文字讓這一節以下的內容多了或少了一層 `<details>` 時，`compose-correction` 以 6 結束，什麼都不寫。`<summary>` 那一行它不檢查：漏掉照樣寫入，之後 `idd-update` 拒絕更新那份正文，補回那一行才會動。`/idd-edit --replace --section` 兩種都不檢查，寫入前的預覽要自己看。
- 更正摘要時，「_更正於 …_」那一行接在這一節的最後，也就是收合裡面：只讀摘要的人看不到它改過。
- 改了收合裡的內容，就再看一次摘要還對不對；不對就一起改。沒有程式檢查兩者說的是不是同一件事。
