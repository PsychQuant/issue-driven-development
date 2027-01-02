# `idd-close --retroactive`：helper 否決什麼，以及為什麼許可要由讀者給（#176、#295、#781）

`idd-close` 的 `--retroactive` 模式替一張已經關閉、沒有結案摘要的 issue 補寫摘要。每一步做什麼、要跑的指令與三件必做的事都在 [`skills/idd-close/SKILL.md`](../skills/idd-close/SKILL.md)〈Retroactive remediation mode〉。本檔寫的是分類的定義，以及這些規定的理由與由來；#781 把它們從那裡移過來，規定沒有變。

**Normative source 是 [`scripts/check-closed-without-summary.sh`](../scripts/check-closed-without-summary.sh) 的 `CLASSIFY` filter**；下一節是它的散文鏡像，兩者衝突時以該 script 為準。

## 分類的判準

**判準只有兩個原始動作，不解析 markdown**（#295 R5）：

1. **「有沒有」**（normative source 的 `present_re` / `bare_re`）—— 把**所有** comment 的**原始文字**逐行看，有沒有任何一行**看起來像** closing-summary heading。判準刻意寬鬆：不分大小寫、任何縮排、blockquote 前綴、1-6 個井號（含全形＃）、井號與字之間的裝飾字元（emoji）、字間的 NBSP／全形空格／零寬空格；另外也認「整行基本上就是那兩個字」的形式（setext 標題、粗體偽標題）。fence 或 HTML comment 內的一樣算。**regex 字面不在此複述** —— 五輪的分岔全部來自散文複述了一份會過期的副本；要看確切形式請讀 normative source 的 `def present_re` / `def bare_re`。
2. **「開頭是不是」** —— 某則 comment 跳過空行與整行 HTML marker 後的**第一行**，是不是那個 heading。

| 分類 | 判準 |
|---|---|
| `compliant` | 某則 comment 的首行以 canonical `## Closing Summary` 開頭 |
| `casing` | 某則 comment 的首行是該 heading 但非 canonical 形式（大小寫、縮排、`_v2` 等） |
| `present` | heading 出現在某處，但沒有任何 comment 以它開頭。**未經驗證**：這一端不判斷它是真 summary 還是引述 |
| `mentioned` | 沒有認出任何 heading，但正規化後找得到那兩個相鄰的字。兩種情況混在這一類且本工具不區分：純散文提及（「我忘了寫 closing summary」），以及辨識器跟不上的真 heading |
| `unrecognised` | **所有 comment 的原始文字裡都找不到**那樣的一行 |

除了 `unrecognised`，每一類都讓 `--retroactive` 中止；各類接著怎麼做，在 skill 的〈Precondition 分類〉。

> **已知盲點（明講，未修）**：判定只讀 **comments**。若有人把 summary 寫進 **issue body** 而非 comment，這裡會判 `unrecognised`（audit 模式叫 `missing`）—— 跑下去就會貼出重複內容。那不是 `idd-close` 的產出路徑（Step 4 發的是 comment），但後果落在破壞性那一側，所以 skill 要求 draft 前看一眼 body。

## 為什麼這樣分類

**為什麼 precondition 不能只用 `startswith`**（#295 的核心）：`--audit-closes` 與本 precondition 共用同一個 marker，所以偵測端的假陽性**不只是噪音，會直接變成不可逆動作** —— 在一張已經有完整 summary 的 issue 上再貼一份。實測某 repo 43 張 closed issue 有 **11 張**（26%）首行是 `## Closing summary` 或 summary 併在別的 comment 裡：舊 precondition 會**全部放行**。那一次是操作者在 draft 前手動核對才攔下來的；契約裡沒有任何一層會擋。

**為什麼判準退回「有沒有」而不是「是不是真的」**（R5 的方向決定）：第 1 到第 4 輪都試圖用 jq 解析 markdown 來分辨真 summary 與引述（fence、HTML comment、縮排、section 邊界）。每加一個機制就長出自己的單向失敗，而且**全部朝同一個方向**：parser 跟不上的真 summary 被判成 `missing`，也就是當時唯一放行不可逆動作的那一類。四輪共找到九種形狀，且清單還在長。所以現在**引述與真 summary 一律當成「有」**。代價明寫：一張只在引述裡提到 marker 的 issue，不再被報成 missing —— 那是漏報，是便宜的方向。

> **這段的結論在 round 12 被收窄了。** 當時寫的是「貴的方向現在**結構上到不了**」；那句話對放寬後的辨識器成立，對**辨識器本身**不成立 —— 只要「認不出來」還能授權，貴的方向就永遠在一次沒想到的形狀之外。真正把它關掉的不是這裡的寬鬆判準，是 helper 交出許可權（見〈許可為什麼由讀者供給〉）。寬鬆判準現在的作用是**加強否決**，不再是唯一的防線。

**`casing` / `present` 是 abort 不是 warn，但理由不同**：

- `casing` —— 首行就是 heading，位置對、形式不對。該做的是**正規化 heading**，不是 retroactive reconstruct。
- `present` —— 這一端**不做判斷**，要人看過。只是引述時，該 issue 其實欠一份 summary，但是**沒有** `--force-present` 這種 flag：由人貼，或先把引述改寫掉再跑。

兩者放行都等於用「補 audit trail」的名義製造重複 audit trail。

helper 的 `--issue N` 模式另外做了一件審計模式沒做的事：它用 REST `--paginate` 抓 comment，**不走** `--json comments` 那條硬上限 100 則、且回**最舊** 100 則的路。closing summary 依定義是**最新**一則，所以審計端是事後修補截斷，gate 端是根本不走那條壞路。

**順序固定**：canonical 首行**最先判**，所以 `## Closing Summary (retroactive — …)`（`idd-close` 自己產出的 heading）落在 `compliant` 而非被 `casing` 分支搶走 —— 那正是 idempotency 依賴的行為。**已知且接受**：`## Closing Summary (draft, do not use)` 同樣讀成 compliant，因此不會被報出來。要擋它就得去界定 heading 尾端，那正是 R5 移除掉的那種解析，而殘留誤差是漏報、不是重複貼文。

## 為什麼 veto 必須執行，不是讀完表自己判（v2.110.0）

在此之前分類表只是散文：沒有任何 runtime 擋得住一個忽略它的執行，機械判定只存在於 helper、而 `idd-close` **並未呼叫它**。也就是說**七輪 verify 的全部成果，要等 agent 剛好讀到那張表才生效**。現在改成真的跑，draft 之前一次、要 post 之前再一次（防 stale list / race / double-post）。

退出碼是**否決權**，不是許可，所以不讀 stdout 的散文再自己決定要不要 abort。`mentioned` 也以 `1` 結束，它**不是**「認出了 marker」：它是「找得到那兩個字、但沒有認出 heading」，gate 訊息本身就這樣寫。helper 在 gate 模式下不會回 0（回 0 是它自己的內部錯誤）。

**`rc != 10` 一律 abort**，**包含所有「不確定」的情況**（抓不到、讀不完整、不是 CLOSED、helper 不在）。動作不可逆時 fail-closed 是唯一安全的預設；把不確定讀成「大概沒有 summary 吧」正是會貼出重複內容的那條路。**helper 不在就跳過 veto** 是同一個錯誤的另一種形狀。

**gate 的路徑為什麼一定要是安裝位置的絕對路徑。** `${CLAUDE_PLUGIN_ROOT}` 必須有值，**沒有 CWD-relative fallback**。原本用的是 shell 的「未設就取預設值」寫法、預設值是一個**相對路徑**——它從當前工作目錄解析 gate 的執行檔，而 `/idd-close` 跑在使用者的 repo 裡。任何一個 clone 下來的 repo 只要在那個相對位置自備一個同名檔，就同時拿到「任意程式碼執行」與「無條件放行」。（那個 literal 不能出現在 `SKILL.md`：`closing-summary-prose-drift` 掃的是那一份。）

早先加的「helper 不在就 abort」關掉了**缺席**那個洞，卻打開了**被替換**這個。這兩者是同一個問題的兩半：gate 的身分必須來自安裝位置，不能來自被稽核的那棵樹。`:?` 只要求**非空**，而非空不是要緊的性質：把 `CLAUDE_PLUGIN_ROOT` 設成**相對**路徑，gate 就從 `$PWD` 解析，那正是被稽核的 repo，也就是加上 `:?` 原本要關掉的那個洞。所以還要再檢查它以 `/` 開頭。

## 許可為什麼由讀者供給（round 12 —— 為什麼 helper 交出了這一半）

**這個 helper 有權否決，沒有權批准。** 兩個方向不是同一種陳述：

| 方向 | 是什麼 | 錯了會怎樣 |
|---|---|---|
| 「marker **在**」 | **觀察** —— 辨識器比對到了東西 | 只會比對過頭 → 少補一次 audit trail（便宜） |
| 「marker **不在**」 | 從「辨識器沒認出來」得到的**推論** | 真摘要換個形狀就中 → 貼出重複內容（不可逆） |

十二輪 verify 全部失敗在**第二個方向、而且只有第二個**。那不是運氣差，是問題的形狀：「讀者會不會看到一個 heading」問的是**算繪後**的結果，而算繪是多對一、preimage 無界的——任何在原始位元上比對的東西，都不可能給出否定的答案。round 10 把形狀比對換成 renderer 式正規化，只買到一輪：正規化仍然是辨識器，round 12 用 `## Clos<b>ing</b> Summary`（剝 tag 時寫進一個**空白**，而 renderer 是**串接**）與 `## 結案摘要`（用這個 repo 自己的語言手寫的摘要）把它打穿。

所以許可改由能回答這個問題的東西供給——**一個讀者**。`rc == 10` 之後必須做完的三件事寫在 skill 裡。

**代價，明講**：`--retroactive` 不再有無人值守路徑。batch（`#34 #36 #38`）仍然可用，但**逐筆**都要走完那三步，不能一次確認全部。這是這次改動唯一的損失，而它換掉的是一個十二輪都沒能修好、且每次失敗都不可逆的授權來源。
