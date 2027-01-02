---
name: idd-reorganize
user-invocable: false
description: |
  當上游 artifact（issue framing / diagnosis / spec）被判定錯誤時，有意識地讓修正**向下傳播**：列出所有建立在它之上的下游產物，逐一裁定「仍然有效 / 需重做 / 作廢」，並留下 re-baseline 紀錄。
  Use when: 走到一半發現「前面就錯了」—— root cause 選錯、scope 切錯、spec 凍進錯誤假設、或多個 issue 糾纏需要重切，而且已建好的東西要作廢或重做、這次不跟著改。同一個 PR（direct-commit 時同一條 branch）跟著改的設計改變不用本 skill：就地寫回 Diagnosis；PR 合併後才擴大的範圍開新 issue（rules/issue-write-back.md，#424）。
  防止的失敗：只改上游那一處文字，而下游已經建在舊版本上的 diagnosis / plan / spec / PR 悄悄留著錯誤前提繼續走。
argument-hint: "#issue [--artifact issue|diagnosis|plan|spec] [--reason '<一句話>']"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Read
---

# /idd-reorganize — 上游錯了，讓修正向下傳播

## 核心原則

> IDD 是 append-only 的鏈：`issue → diagnose → (plan | spec) → implement → verify → close`。每個 artifact 都建立在前一個之上，所以**上游一錯，下游全部繼承並放大**。
>
> `idd-edit` 改的是**一處文字**；本 skill 處理的是**結構性**的錯 —— 修正必須被推到每一個已經建在錯誤前提上的地方，否則它們會安靜地繼續走。

## 何時用（與相鄰工具的分界）

| 情境 | 用 |
|---|---|
| 一處措辭、typo、補一句說明 | `/idd-edit` |
| 進度 / phase / checklist 同步 | `/idd-update` |
| 實作之後定案的設計改變，同一個 PR（direct-commit 時同一條 branch）跟著改，例如 verify-fix 期間 | 就地寫回 Diagnosis 與 Plan（[`rules/issue-write-back.md`](../../rules/issue-write-back.md)，#424） |
| PR 合併後才擴大範圍，已建好的東西照樣有效 | 開新 issue 承接（[`rules/issue-write-back.md`](../../rules/issue-write-back.md)，#424） |
| **上游 artifact 的前提錯了，下游已經建在它上面，要作廢或重做，而且這次不跟著改** | **本 skill** |
| 只是實作沒寫好，前提沒問題 | 照常 `/idd-implement` 修 |

判準一句話：**問題出在「我們當初理解錯了什麼」，而不是「我們寫壞了什麼」時，用這個。**

## Execution

### Step 0: Bootstrap Stage Task List（強制）

```
TaskCreate(name="name_the_wrong_artifact", description="Step 1: 明確指出哪一個上游 artifact 錯了（issue framing / diagnosis 的 root cause / Strategy / plan / spec 的某條 acceptance criterion），以及它錯在哪 —— 一句話，不是一段")
TaskCreate(name="enumerate_downstream", description="Step 2: 機械枚舉所有建立在它之上的產物：後續 comment、plan、spec/proposal/tasks、branch、PR、已 merge 的 commit、以及引用本 issue 的其他 issue")
TaskCreate(name="adjudicate_each", description="Step 3: 逐一裁定 still-valid / redo / invalidate，每一項都要寫理由（無理由的裁定等於沒裁定）")
TaskCreate(name="propose_corrections", description="Step 3.5 (#351): 判為 redo / invalidate 且屬 issue body / comment 內容的項目 → Re-baseline 加 ### Proposed Corrections（目標、段落、錯在哪、/idd-edit ... --correct 指令）；attended 逐項 AskUserQuestion，unattended 只列不做；絕不自己 PATCH 目標或寫歸檔")
TaskCreate(name="post_rebaseline_record", description="Step 4: post 一則 ## Re-baseline comment，記錄錯在哪、影響了什麼、每一項的裁定與理由")
TaskCreate(name="execute_redo", description="Step 5: 對判為 redo 的項目，依其類型 chain 到對應 skill（diagnosis → /idd-diagnose；plan → /idd-plan；spec → /spectra-propose）")
TaskCreate(name="sync_phase", description="Step 6: /idd-update 把 phase 退回到重做的起點（例如 diagnosis 重做 → phase 退回 created）")
```

完成每一步立即 `TaskUpdate → completed`。**靜默完成 = 違規。**

### Step 1: 指名錯的那一個 artifact

**一句話說清楚錯在哪。** 「diagnosis 不夠好」不算；「diagnosis 把 root cause 判成分類器的 regex，實際上在取得層」才算。

若說不出一句話，代表還沒診斷完 —— 先回去 `/idd-diagnose`，不要用本 skill 掩蓋一個還沒想清楚的判斷。

### Step 2: 枚舉下游（機械，不憑印象）

```bash
# #683: under a name the repository no longer has (renamed, transferred) a search answers zero results, no error
CUR=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/repo-current.py" --repo "$REPO") && [ -n "$CUR" ] && REPO="$CUR"
gh issue view $N --repo $REPO --json comments --jq '.comments[] | "\(.createdAt[0:10])  \((.body | split("\n")[0])[0:70])"'
gh pr list --repo $REPO --state all --search "in:body \"#$N\""   # 精確比對見 references/pr-issue-matching.md
REF_RE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-ref.py" --repo "$REPO" "$N") || { echo "✗ idd-reorganize: the commits of #$N cannot be looked up (reason above)" >&2; exit 1; }   # 有邊界的比對（#348），也認 $REPO#N（#993）
git log --oneline -E --grep="$REF_RE"
ls openspec/changes/*/ 2>/dev/null                                # spec-driven 路徑的產物
gh issue list --repo $REPO --state all --search "#$N"             # 引用本 issue 的其他 issue
```

**枚舉要機械**。憑印象列下游，正是 #200 要修的那個失敗 —— 漏掉的那一項不會舉手。

### Step 3: 逐一裁定

| 裁定 | 意義 | 必須附 |
|---|---|---|
| `still-valid` | 該產物不依賴錯掉的那個前提 | **為什麼不依賴** —— 這是最容易搞錯的一格 |
| `redo` | 依賴了，且要重做 | 從哪一步重做 |
| `invalidate` | 依賴了，且不該存在了（例如整條 branch 走錯方向）| 怎麼處置（關 PR？revert？留著加註？）|

**`still-valid` 要最嚴格地審。** 「看起來沒關係」是這個 skill 最常見的失效方式：下游產物往往在不明顯的地方繼承了上游的前提（一句措辭、一個測試的斷言理由、一段 CHANGELOG 的因果敘述）。

### Step 3.5: Proposed Corrections（#351）

Step 1 那個錯的 artifact 與 Step 3 判為 `redo` / `invalidate` 的項目，若是 **issue body 或 issue comment 的內容**，就提議就地更正；spec / plan 檔、code、PR 不走這條（`/idd-edit` 不處理，照 Step 5 重做）。附在 Step 4 的 Re-baseline comment 末尾，一項一列：

```markdown
### Proposed Corrections
| # | Target | Section | 錯在哪 | Command |
|---|--------|---------|--------|---------|
| 1 | comment:<id> | ### Root Cause / Analysis | root cause 層級判錯，正確是 `gh` 取得層 | `/idd-edit comment:<id> --correct --section '### Root Cause / Analysis' --body-file '<執行時建的檔>'` |
```

- `<id>` 是數字 REST id（URL 的 `#issuecomment-` 後綴）；issue body 寫 `issue:<N>`，只能 `--section`；整則 comment 的更正，Section 那一格寫 `（整則）`（#377）。替換內容附在表下 `<details>`，使用者選了執行才寫進用 `mktemp -d "$HOME/.cache/idd/writeback/XXXXXX"` 建的新目錄（見下方 attended 那一點），`--body-file` 指向它；不放 `$VERIFY_DIR` 或 `$TMPDIR`（那是這一輪的暫存，使用者決定執行時可能已被清掉；sandbox 內外看到的 `$TMPDIR` 也不同）。
- 「錯在哪」只寫位置與錯誤類型加正確內容，不重述錯的值 —— 重述就等於再留一份錯誤。
- 替換內容須原樣保留原話引文（引用區塊裡某一行含下列七個標籤之一；封閉列舉，只有這七個，不得依性質相似類推：`Original text`、以 `**Original` 開頭的粗體標籤（含 `**Original**`）、`**Point i**`（比對 `**Point `）、`**原始`、`**原文`、`(verbatim)`、`（逐字）`）；`## Current Status`、`### Clarity Surface` 不提議（`/idd-edit` 會拒絕）。錯誤落在 issue 正文裡不屬於任何標題的文字（最後一條 `---` 之下，例如 IC_R011 的 `**Source**` 註腳；或第一個標題之前）時，`--correct` 搆不到（comment 裡的這類文字用 `--scope whole-comment`），改提 `/idd-comment #N --type correction`（issue 正文沒有 comment id，`--type errata` 用不了）；issue 正文不是你開的也一樣。目標 comment 作者不是你自己（目前登入的 gh 使用者；repo OWNER 不是你時，OWNER 寫的也算其他人，bot 寫的也算），或目標是 verify 報告（第一行是 `## Verify: #N`，自己貼的也算，#538）→ 改提 `/idd-comment #N --type errata --target-comment <id> --body "..."`。
- **Command 欄是提議，不是照貼的指令**：這張表貼在 GitHub 上，協作者改得到。attended 執行時，用本 skill 自己的值重組引數 —— 目標只能是 `comment:<全數字>` 或 `issue:<全數字>`，section 必須是一行 ATX 標題（一到六個 `#`、一個空格、標題文字） —— 交給 idd-edit 的引數照 shell 的寫法：每個值用單引號包住（值本身含單引號時寫成 `'\''`，GitHub 上的標題可能含單引號）；idd-edit Step 1 先照 shell 規則切開、再重新包，所以不會疊成兩層。不符就不執行。**絕不**把 GitHub 上那一格原樣貼進指令。`--correct` 不會把 `--reason` 發佈到任何地方（標記只帶 backup id 與日期），所以指令不帶 `--reason`。
- **attended**：Re-baseline 貼出後逐項 `AskUserQuestion`（現在執行 / 先不要）；選執行才以上一點重組的引數呼叫 `/idd-edit`，這一題就是確認（#424），所以問句裡附上該項替換內容的全文與 `--note` 那一句；選了執行才把替換內容寫進 `mktemp -d "$HOME/.cache/idd/writeback/XXXXXX"` 建的新目錄（先 `mkdir -p "$HOME/.cache/idd/writeback"`，`finish` 後刪掉），`--body-file` 指向它，重組的引數另帶 `--repo <本 skill 解析出的 owner/repo>` 與 `--note '<一句話：現在正確的內容>'`；`/idd-edit --correct` 顯示預覽後直接寫入，不再問第二次（隱私命中、#272 那一題、沒有寫入權的 repo，它照舊會問）。**unattended 只列不做**：不呼叫 `/idd-edit`。
- 本 skill **永不**自己 PATCH 目標、也不寫歸檔 —— 改寫只經 `/idd-edit`。

### Step 4: Re-baseline 紀錄

```markdown
## Re-baseline

### 錯的是什麼
{哪一個 artifact，錯在哪 —— 一句話}

### 為什麼現在才發現
{誠實寫。「verify 第 N 輪抓到」「實作到一半撞到」「使用者指出」都可以，重點是留下這個訊號給下次}

### 下游影響與裁定
| 產物 | 裁定 | 理由 |
|---|---|---|
| ... | still-valid / redo / invalidate | ... |

### 重做起點
{phase 退回到哪裡，下一個指令是什麼}
```

**「為什麼現在才發現」這一欄不可省。** 它是唯一會累積成「我們的上游錯誤都長什麼樣」的資料 —— 而那正是 MANIFESTO「設計階段的抽象度，作者自己看不出來」那條規則的證據來源。

### Step 5–6: 執行重做、退回 phase

依裁定 chain 到對應 skill，並用 `/idd-update` 把 phase 退回重做的起點。**phase 必須真的退回** —— 留在 `implemented` 而實際上 diagnosis 正在重做，會讓 `/idd-list` 與 `/idd-close` 對這張 issue 說謊。

## 鐵律

- **不用本 skill 掩蓋「還沒想清楚」。** Step 1 說不出一句話就回去 diagnose。
- **枚舉必須機械。** 憑印象列下游 = 重演本 skill 要修的失敗。
- **`still-valid` 要寫理由。** 沒有理由的 still-valid 就是沒有裁定。
- **不刪除既有 artifact，但錯的敘述不留在 AI 讀得到的地方。** 兩種情況分開處理：
  - **判斷被後來的資訊推翻**（當時依手上的資料是合理的）→ 原 diagnosis 留著並標 superseded —— 「當時為什麼那樣想」是下次的資料。
  - **敘述本身確定是錯的**（事實、數字、root cause 判錯）→ 依 Step 3.5 提議 `/idd-edit --correct` 就地更正；舊版由它歸檔（可 restore，不是抹掉），改了什麼記在 Re-baseline comment。只標 superseded 而不更正，錯的敘述會繼續被之後的 session 當成記憶讀進去（#351）。
- **phase 要退回。** 否則工具鏈會對這張 issue 說謊。

## 實例（本 repo，PR #297）

`#295` 的 diagnosis 判定 root cause 是「marker 的比對方式」，Strategy 是「分四類 + 解析 markdown」。走到第五輪，維護者裁定**拆掉 parser**；走到第七輪才發現真正的 root cause **根本不在分類器**，在 `gh` 的取得層（只回最舊 100 則 comment）。

下游影響：diagnosis 的 Strategy、四輪的測試斷言理由、CHANGELOG 的因果敘述、以及散文 reader 對「判準是什麼」的四份描述，全部建立在那個錯誤的 root cause 上。那次是**人工**逐一回頭修的 —— 而「散文與實作分岔」連續四輪復發，正是因為沒有一個機制在推動這種傳播。這張 skill 就是要讓那件事變成一個有步驟、有紀錄的操作。
