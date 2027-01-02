# 找「引用某 issue 的 PR」——精確比對契約（#293 / #305 / #366）

## 問題

GitHub 的 issue/PR search **對 `#N` 做 tokenize 後的比對，不是 issue-reference 解析**。加引號也不會變成精確比對。實測（`PsychQuant/perspective-writer`）：

```
$ gh pr list --state merged --search 'in:body "#7"' --json number
[{"number":2}]            # PR #2 body 內實際出現的是 codex-pro#7，不是 #7

$ gh pr list --state merged --search 'in:body "#10"' --json number
[{"number":2}]            # PR #2 body 內根本沒有 #10
```

所有呼叫點都直接把 `.[0]` 當答案用，所以誤配會安靜地變成錯誤的 gate 判定、錯誤的 branch、錯誤的 verify 目標。

## 契約

**search 只當粗篩，判定一律在 client 端做。**

```bash
# 0. 先取 repo 的現行名稱
# #683: under a name the repository no longer has (renamed, transferred) a search answers zero results, no error
CUR=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/repo-current.py" --repo "$REPO") && [ -n "$CUR" ] && REPO="$CUR"

# 1. 粗篩（縮小結果集，允許誤中）
CANDIDATES=$(gh pr list --repo "$REPO" --state "$STATE" \
               --search "in:body \"#${N}\"" \
               --json number,body,createdAt,headRefOid,mergedAt)

# 2. 精篩：#N 前面不得緊鄰 [A-Za-z0-9_/-]，後面不得緊鄰數字
#    —— 這一條同時排除 owner/repo#N 與 repo#N 的跨 repo 形式，以及 #12 誤中 #123
MATCHED=$(printf '%s' "$CANDIDATES" | jq --argjson n "$N" '
  map(select((.body // "") | test("(^|[^A-Za-z0-9_/-])#\($n)([^0-9]|$)")))')

# 3. 時序檢查（#305）：PR 若在 issue 開立之前就建立，不可能是它的 feature branch
ISSUE_CREATED=$(gh issue view "$N" --repo "$REPO" --json createdAt --jq .createdAt)
MATCHED=$(printf '%s' "$MATCHED" | jq --arg t "$ISSUE_CREATED" 'map(select(.createdAt >= $t))')
```

**多筆命中時不得預設取 `.[0]`** —— 依呼叫點的語意決定（最新 merge、或提示使用者），並把「有多筆」這件事印出來。

## 「引用」有兩層：宣告與提及（#366）

上面那條精篩回答的是「這個 PR 的 body 有沒有出現 `#N`」，也就是**提及**。「這個 PR 在處理這張 issue」是另一個問題：實測一個 repo 的 9 張 issue，有 5 張只被別的 PR 在「Recorded, not changed」那類句子裡提到。把提及當成「已有人在做」，會誤擋。所以：

| 層 | 判準 | 用途 |
|---|---|---|
| **宣告** | body 在**非 fenced 區**有一行以 `Refs`／`Closes`／`Fixes`／`Resolves`（不分大小寫）開頭，且該行有精確比對的 `#N` | 「這個 PR 在處理這張 issue」 |
| **提及** | body 有精確比對的 `#N`，但不是宣告 | 只提供脈絡，**不得**據此擋任何動作 |

兩層都套用上面的精篩與時序檢查。

**不在這裡回答的**：處理**不同** issue 的兩個 open PR 改到同一份檔案。開工時不查，由 PR review 處理；一次開工多張 issue 時，重疊改由 `scripts/issue-overlap.py` 比對它們的 Diagnosis（#374）。

## 「這張 issue 現在有沒有人在做」：共用 helper（#366）

查詢「issue N 是否已有 PR 或 branch 在處理」**只有一個實作**：`scripts/check-existing-work.sh`。呼叫端不得自帶 pattern。介面、退出碼與證據種類以 spec `idd-existing-work-lookup` 為準；這裡只留會被讀者拿去推論的部分，**而且是封閉列舉**：

**證據只有這六種，不得依相似性類推第七種**（不比對內容，只比對有沒有引用）：

| 種類 | 內容 | 效果 |
|---|---|---|
| E1 | open PR，宣告該 issue（上表）；head 是 `idd/N`／`idd/N-*` 時為自家的 resume | 擋 |
| E2 | open PR，只提及 | 只顯示 |
| E3 | 已 merge 的宣告 PR，issue 仍 OPEN；merge 之後 issue 被 reopen 過則只顯示 | 擋 |
| E4 | remote branch `idd/N` 或 `idd/N-*`，且不是已 merge 的殘留；或只在這個 clone 裡、同樣命名、有預設 branch 以外 commit 的 branch（`"local": true`：先前的 run 在 push 之前停下） | 只顯示，verdict `resume` |
| E6 | 不在預設 branch 上、commit 訊息有以 `Refs` 開頭的一行帶 `#N`，且 branch 不是已 merge 的殘留 | 只顯示 |
| E7 | issue 自己的 `## Current Status` 裡、`**PR**:` 那一行點名的 open PR，而且不是 E1（#871）；head 是 `idd/N`／`idd/N-*` 時為自家的 resume | 擋；issue 作者沒有寫入權時只顯示（`"trusted": false`） |

- **為什麼沒有「其他前綴的 branch」**：多個 issue 的 branch 名（`codex/119-124-…`）只會被認出第一個號碼，範圍與成對也無法由名稱分辨；沒開 PR 的 branch 由 E6 兜底。
- **已 merge 的殘留 branch** 用 `headRefOid` 判定（branch tip 等於某個 merged PR 的 head commit），不用 branch 名。squash merge 的 repo 裡，已結案 issue 的 branch 仍在，tip 也不是預設 branch 的祖先。
- **E7 讀的是 issue 的正文，不是 PR 的**（#871）：PR 的內文沒提到這張 issue 時，別的證據都看不到它。只認那一行開頭的 `#P`、`<這個 repo>#P` 與這個 repo 的 PR 網址，幾個時用逗號或 `、` 隔開，讀到第一個別的字就停：`none yet, wait for #327` 一個都沒有，`#328 (stacked on #327)` 只有 328。號碼前面可以有的只有這些（封閉列舉，不得類推）：`PR`、`draft`、`open` 這三個字（不分大小寫，後面可有冒號）、開頭的括號、反引號、粗體或斜體記號，所以 `PR #327`、`draft #327`、`(#327)` 都算。刪除線與 HTML 註解裡的不算。同一行後面還有別的 open PR 時它不是證據，不影響 verdict；verdict 不是 `blocked` 時 `reason` 寫出它沒有被算進去，讓人看得到（它自己宣告了這張 issue 時就是 E1，不另外寫）。別的 repo 的 PR、已合併或關閉的 PR、那一段以外的同一行都不算。正文的作者改得到正文，而任何人都能開 issue，所以只有作者是 `OWNER`／`MEMBER`／`COLLABORATOR` 時才影響 verdict；其他作者的只顯示，verdict 不是 `blocked` 時 `reason` 也寫出那個 PR，因為有的呼叫端只印 verdict 與 `reason`。`reason` 有字不代表要停。PR 比 issue 早建立也算：這裡是 issue 指名 PR，不是搜尋撞到號碼。`--issues-file` 給的 issue 不看 E7（列表沒有作者的寫入權）。`idd-close` 的 PR gate 不用它。
- **verdict**：`blocked`（有非自家的 E1、非自家而作者有寫入權的 E7，或未被 reopen 免除的 E3）、`resume`、`unknown`（查詢失敗或列表達上限，**不是** `clear`）、`clear`。
- **已合併的清單讀到多遠（#955）**：由新到舊一頁一頁讀，讀到比這次要查的 issue 裡最早那一張還早的 PR，而且已經讀到 100 筆已合併的，就停。最多讀 1000 筆已合併的；GitHub 把沒有合併就關掉的 PR 排在同一份清單裡，它們不算在這 1000 筆，但整份清單最多讀 30 頁（`--pr-limit` 要的更多時，是它填滿的頁數的三倍）。到了其中一個上限還沒讀到那裡，比讀到的更早的 issue 是 `unknown`，原因寫出是哪一個上限、讀到哪一天。中間有一頁讀不到就停在那裡，前面讀到的照算。清單對某一張 issue 沒有讀完時，那一張的答案帶 `merged_unread`（原因），不管 verdict 是什麼；`/idd-list` 看它決定要不要說那一張的已合併 PR 沒查完。
- **讀清單的途中有 PR 離開清單（#955）**：已關閉的 PR 被重開，或 open 的 PR 被關掉時，後面的往前移，下一頁開頭的幾筆就不在任何一頁上。所以每一頁都從前一頁的最後一筆或更前面開始讀；新的一頁裡沒有一筆是讀過的，就知道有 PR 離開了，退回去再讀。退了三次還是接不上，就是一次讀取失敗（`the list changed while it was read`），不是上限。兩份清單與程式 repo 的兩份都這樣讀。
- **清單沒讀到底的例外只有一個，不得類推到 open 的清單或其他查詢（#471）**：已合併的清單沒有讀到底時，逐張 issue 看讀到的最舊一筆 PR 的**建立時間**。它早於 issue 的建立時間，沒讀到的部分就不影響那張 issue：verdict 照證據判定，`notes` 加一行說明，`truncated` 仍是 `true`。理由：清單依建立時間由新到舊排，沒讀到的 PR 都建立得更早；而在 issue 之前建立的 PR 本來就不回報（上面的時序檢查）。界線是建立時間，不是合併時間：建得早、issue 之後才合併的 PR 會排在清單後段，用合併時間當界線會漏看它。其他情況（最舊一筆與 issue 同時或更晚建立、清單不是由新到舊排、PR 沒有建立時間）照舊是 `unknown`。
- **讀更多筆，以及分辨「上限」與「讀取失敗」（#940）**：`check-existing-work.sh --pr-limit L`（100 到 10000）讓兩份清單各最多讀到 L 筆 open 的與 L 筆已合併的；沒有帶時各是 1000 筆（#955）。open 的清單一頁一頁讀到底，讀滿上限才算沒讀完：那時沒有其他證據的每一張都是 `unknown`，因為沒讀到的任何一筆都可能是它的。輸出的 `limits` 列出 `errors` 裡屬於這支檢查自己上限的那幾項（清單比讀的長、順序不是預期的）；其他的 `errors` 都是讀取失敗，再讀一次可能就有答案；只跟一張 issue 有關的讀取失敗（例如讀不到 E7 那張 issue 的作者）也在裡面，不管那一張的結論是什麼。rest mode 判斷能不能接手 open PR 時用這兩個。
- **一次問很多張時，各張分開算（#954）**：讀不到某一張 issue、它的作者（E7）或它的 reopen 紀錄，只有那一張是 `unknown` 或照擋（reopen 紀錄讀不到的 E3 帶 `"events_unread": true`），`errors` 寫出那次讀取，其他張照自己的證據判定。沒有讀到底的清單也是逐張看。整個呼叫共用的讀取（PR 清單的第一頁、`git fetch`、預設 branch）失敗時，沒有會擋的證據的每一張都是 `unknown` 或 `resume`。`rest-queue.py next` 就是這樣一次問完還沒試過的候選；那一次有讀取失敗時，它只採用確定會擋的（E1、E7，或讀到了 reopen 紀錄的 E3），`resume` 可能只是認不出來的殘留 branch，輪到時單獨再問。
- 已知的邊界：「已 merge 的殘留 branch」只認得讀到的那些 PR 的 head commit（通常是 100 筆已合併的，查舊 issue 時更多）。更早建立的 PR 留下的 branch 若帶 `Refs #N` 的 commit，會以 E6 顯示（只顯示，不影響 verdict）。

## commit 訊息：同一條邊界（#348）

找「引用 issue N 的 commit」也用上面的精篩：`#N` 前面不得緊鄰 `[A-Za-z0-9_/-]`，後面不得緊鄰數字。`git log --grep` 只是子字串比對，`#10` 會找到 `#107`、`x#100`、`other/repo#10`。git 沒有 look-behind，所以 pattern 由 `scripts/issue-ref.py` 從 `scripts/lib/issuerefs.py`（`git_ere`）產出，呼叫端照下面寫，不自己拼：

```bash
REF_RE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-ref.py" --repo "$GITHUB_REPO" "$NUMBER") || exit 1   # 不是 issue 號或 OWNER/REPO：停下，空的 --grep 會命中每一個 commit
git log --oneline -E --grep="$REF_RE"
```

**這個 repo 自己寫在前面也算（#993）。** `--repo OWNER/REPO` 是 issue 所在的 repo。這時 commit 寫 `#N` 或 `OWNER/REPO#N` 都是這張 issue（完整寫法不分大小寫，前面不得緊鄰 `[A-Za-z0-9_./-]`）；前面是別的 repo，仍是別的 issue。只認傳進去的那個名稱：`idd-verify` Step 0.5 與 `idd-report` 先用 `repo-current.py` 取現行名稱，改過名時不算前面寫舊名稱的 commit，改名之後才寫的也一樣，因為不會用舊名稱再查一次。會用舊名稱查的只有 `idd-reorganize` Step 2：`scripts/reorganize-downstream.py` 替它知道的每個名稱（現行的、使用者給的、`origin` 的）各取一個 pattern，一起查。其他步驟用手上的名稱，它還是舊名稱時，前面寫新名稱的 commit 不算。呼叫端一律傳 `--repo`；沒有填或不是 `OWNER/REPO` 時 script 以 exit 2 停下，不退回只找 `#N`，因為那樣會安靜地漏掉 commit。

`--then " scope"` 讓一段文字接在號碼後面（`#N scope`）。呼叫點：`idd-update` Step 3、`idd-close` Step 1、Step 1.6（含 `scripts/close-final-state.py`，它以 `-E` 讀 pattern）、Step 4.5、cluster 結案的各份摘要與 `--retroactive` 的 Step 2、`idd-issue` Step 4.8、`idd-verify` Step 0.5、`idd-comment` 回覆的查證、`idd-all-chain` 的報告、`idd-report`、`idd-reorganize` Step 2（由 `scripts/reorganize-downstream.py` 呼叫，#959），以及直接 import 模組的 `scripts/marketplace-members.py`（縮小發布候選；沒有 `--github-repo` 時不知道是哪個 repo，只找 `#N`）、`scripts/ic-stale.py` 與 `scripts/no-repo-change.py`。`idd-verify` Step 0.7 比對的是已經抽出的 `#N` 清單，用整行比對（`grep -qx`）。`scripts/tests/commit-issue-ref` 檢查以上各點。

## 為什麼不用 GitHub 記下的引用（timeline 的 `cross-referenced`）

那是最接近權威的來源，但語意不完全一致：它包含任何 cross-reference，不限於「這個 PR 要修這個 issue」。GraphQL 裡叫 `CrossReferencedEvent`；REST 是 `GET repos/R/issues/N/timeline`，雲端 session 也讀得到。**本契約是務實解，不是權威解** —— 這一點要留在實作註解裡，免得後人以為問題已從根解決。

**唯一的例外是 `idd-reorganize` Step 2（#959）**，不得類推到其他呼叫點：它要的正是「任何引用這張 issue 的東西」，不是「在處理這張 issue 的 PR」，所以 `scripts/reorganize-downstream.py` 讀 timeline，不做文字搜尋；它也用 timeline 的 `referenced` 補上已經不在任何 branch 上的 commit。2026-12-25 在這個 repo 用 50 張 issue 與正文、留言逐一比對過：沒有漏掉引用，事後編輯進去的也有；後來被編輯掉的仍會列出來。寫在反引號或程式碼區塊裡的號碼不算引用，登入的帳號看不到的 repo 不會出現，用 Development 欄手動連結的只有 `connected` 事件、沒有說是哪一個。

## PR 開在另一個 repo 時：只認完整寫法（#813、#816、#817）

issue 所在的 repo 與放程式的 repo 是兩個 repo 時（issue tracker 與程式分開），PR 開在程式 repo，引用寫成 `OWNER/REPO#N`。這種 PR 由 `scripts/lib/issueprs.py` 查，它是這個查詢的唯一實作：`scripts/check-existing-work.sh`（開工前的檢查，#861，見下）、`scripts/issue-prs.py`（`idd-close` Step 1.5、1.55、4.5）、`scripts/marketplace-members.py`（Step 6.5）與 `scripts/ic-stale.py`（Step 0 之後的提示）都呼叫它，不自帶 pattern。

到哪個 repo 查，由這個 clone 的 `origin` 決定（`scripts/origin-repo.py`）。只有這四種，不得類推第五種：

| `origin` | 查哪裡 | 算數的引用 |
|---|---|---|
| 就是 issue 的 repo | issue 的 repo | 上面的精篩（`#N`），或 `<issue 的 repo>#N` 的完整寫法（#993） |
| github.com 上的另一個 repo（獨立的程式 repo、fork、站在無關的 clone 用 `--repo`） | `origin` 那個 repo | **只有** `<issue 的 repo>#N` 的完整寫法（不分大小寫；前面不得緊鄰 `[A-Za-z0-9_./-]`，後面不得緊鄰數字）。那邊的裸 `#N` 是它自己的編號，一律不算 |
| 另一個 host 上的 repo | 不查 | 呼叫端印出「沒有查」，不當成「沒有 PR」 |
| 沒有 `origin`，或 URL 讀不成一個 repo | 不查 | 與 #813 之前相同 |

第一列的完整寫法只用在讀已合併 PR 的兩個呼叫端（`marketplace-members.py`、`ic-stale.py`）。會擋人的檢查（`check-existing-work.sh`、`idd-close` Step 1.5 與 1.55），以及同樣讀已合併 PR 的 `idd-close` Step 4.5 與 `no-repo-change.py`，在 issue 的 repo 裡照舊只認 `#N`。

第二列因為只認完整寫法，fork 與無關的 clone 不會誤中：它們的 PR 不會在號碼前面寫 issue repo 的名字。宣告與提及的分法、時序檢查（PR 不得早於 issue）與上面相同。

**開工前的檢查（#861）**：`check-existing-work.sh` 在 `origin` 是 github.com 上的另一個 repo 時，另外讀那個 repo 的 open 與已合併 PR，照完整寫法算 E1、E2、E3（證據帶 `"repo"`，`ref` 寫成 `PR OWNER/REPO#n`）；兩份清單一次呼叫各讀一次，不隨 issue 數增加。branch 本來就讀 `origin`，所以預設 branch 與「已 merge 的殘留」也改以那個 repo 為準。兩份清單分開讀：一份讀不到，另一份的證據照算。「已 merge 的殘留」看讀到的那幾頁裡每一張已合併 PR 的 head，不管它是不是早於 issue 建立（至少最新的 100 筆已關閉的 PR；更早的認不出來，與 issue repo 的清單相同）。有清單讀不到或沒讀完時（沒讀完是逐張看的：讀到的最舊一筆比那張 issue 早，對它就是讀完，#954）：有確定會擋的證據仍是 `blocked`，其餘一律 `unknown`，包括原本會是 `resume` 的（沒讀到的 PR 裡可能有會擋的）；證據照列。`origin` 在別的 host 時不讀，`notes` 寫明。帶 `--skip-branches` 時不看 `origin`。`idd-close` Step 1.5 不用這些帶 `repo` 的證據，它用 `issue-prs.py`。

清單走 REST（`gh pr list --search` 是 GraphQL，cloud session 會被擋），依建立時間由新到舊讀，讀到第一個早於 issue 的 PR 就停；讀了十頁還沒停就是沒讀完，結果是「查不到」，不是「沒有」。

## 呼叫點

三類：**用 helper**（上一節，沒有自己的 pattern）、**用共用模組**（Python 的呼叫端 import `scripts/lib/issuerefs.py`，宣告與提及兩層的規則只寫在那裡；helper 自己也是 import 它）與**自帶 jq 精篩**（上面「契約」那段）。`scripts/tests/issue-refs` 用同一組 PR body 檢查 helper 的 E1／E2 與索引的宣告／提及分法相同。

| 位置 | 用途 | 方式 | 誤配後果 |
|---|---|---|---|
| `skills/idd-all/SKILL.md` Step 0.4 | 開工前檢查（PR 模式在建 branch 之前） | helper | 重複診斷與實作 |
| `skills/idd-all-chain/SKILL.md` Phase 0.4 | 開工前檢查 | helper | 同上 |
| `skills/idd-implement/SKILL.md` 入口 | 直接被呼叫時的開工前檢查 | helper | 同上 |
| `skills/idd-diagnose/SKILL.md` Step 1 之後 | 寫進 Diagnosis 的 `### Existing work`，只報告 | helper | 診斷漏掉已有的 PR |
| `skills/idd-close/SKILL.md` Step 1.5 | PR gate | helper（gate 語意不變：E1 與 E2 都擋） | 誤以為有未 merge 的 PR → **擋住合法的 close** |
| `skills/idd-close/SKILL.md` Step 1.55 | branch resolution | 自帶 jq；多筆命中時每一筆都檢查，不取第一筆（#533），由 `scripts/tests/close-merge-lookup` 照原文執行（#375） | 只檢查到別的 PR 的 headRefOid → 替錯的 branch 回報乾淨 |
| `skills/idd-close/SKILL.md` Step 1.5、1.55、4.5 | `origin` 是另一個 repo 時，那個 repo 的 PR | `scripts/issue-prs.py`（上一節；只認完整寫法） | 漏看程式 repo 裡還開著的 PR 就結案 |
| `skills/idd-close/SKILL.md` Step 6.5、Step 0 之後的提示 | 已合併 PR 的檔案與 commit | `scripts/lib/issueprs.py`（上一節；只認宣告） | 拿別張 issue 的 PR 當證據 |
| `skills/idd-verify/SKILL.md` Step 0.5 | auto-detect input source | 自帶 jq | 對錯的 PR 跑 verify |
| `skills/idd-report/SKILL.md` | 統計 | 自帶 jq | 數字偏誤 |
| `skills/idd-list/SKILL.md` Step 3.5 | 已合併的宣告 PR（E3）：列表的 open issue 一次查完，state 與建立時間取自列表（`--skip-branches --issues-file`，#581） | helper | 已經做完的 issue 被導去重新診斷 |
| `skills/idd-list/SKILL.md` Step 3.5（`scripts/pr-ref-index.py`） | issue→PR 索引與 cluster | 共用模組 `scripts/lib/issuerefs.py`，與 helper 同一份（#368）；只有宣告算「有 PR」，只提及的不顯示、只在 footer 計數 | 把別的 PR 當成這張 issue 的 PR，下一步指到錯的 PR |
| `references/pr-flow.md` | 文件範例 | 文字 | 會被照抄 |
| `references/usecase-routing.md` | 文件範例 | 文字 | 會被照抄 |
| `references/external-agent-delegation.md` | 文件範例 | 文字 | 會被照抄 |
