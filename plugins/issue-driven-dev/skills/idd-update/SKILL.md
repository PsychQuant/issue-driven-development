---
name: idd-update
user-invocable: false
description: |
  更新 GitHub Issue body 的 Current Status 區塊，反映最新進度。
  保留原始記錄（Problem/Type/Expected），只更新狀態區塊。
  由其他 idd-* skills 在結尾自動呼叫；使用者說要同步某張 issue 的現況時，Claude 也直接呼叫。不叫使用者自己跑。
  支援 batch mode（v2.34.0+）：多個 #N 依序 sync（如 `#34 #36 #38`），最 idempotent 的 batch。
  Use when: issue 狀態改變時（自動），或使用者說某張 issue 的現況過時、要同步。
  防止的失敗：issue body 過時，要讀完所有 comments 才知道現狀。
argument-hint: "#issue [#issue ...] e.g. '#42' or '#34 #36 #38' (batch)"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Read
  - Edit
---

# /idd-update — 同步 Issue 現狀

> **Cloud session（#416）**：在 Claude Code 雲端 session（`CLAUDE_CODE_REMOTE=true`）裡，GitHub GraphQL 被封鎖：本 skill 的 `gh issue|pr|label|repo` porcelain 與 `gh auth status` 依 [`references/claude-code-remote-tools.md`](../../references/claude-code-remote-tools.md) 改走 REST（讀取用 `scripts/lib/gh-rest.sh`，issue 寫入仍經 `scripts/gh-egress.sh`）。

保持 issue body 永遠反映最新狀態，不用翻 comments 就知道現在在哪。

## 核心原則

> 原始記錄不動，現狀即時更新。Comment 是歷史，Body 是現狀。

## Batch mode（v2.34.0+）

`idd-update #34 #36 #38` 對 3 個 issue 依序 fetch + 重組 Current Status + body edit。Pure idempotent，最安全的 batch 之一。完整契約見 [batch-and-cluster.md](../../references/batch-and-cluster.md)。

實用情境：phase 從 verified 進到 closed 後一次 sync N 個 issue 的 body；或重啟 session 後想看哪些 issue 卡哪一階段，先 batch update 確保 body 是最新狀態。

## When to use `idd-issue` multi-finding mode instead（v2.55.0+）

如果你要做的是「**從一個 source 文件抽多個 findings,部分 update 既存 issue Current Status**」(罕見場景:transcript 含 5 個對既存 in-flight issues 的 progress 紀錄),**不要**手動跑 `idd-update` 多次,改用 `idd-issue` multi-finding mode:

```bash
idd-issue source.docx       # auto-trigger when source contains ≥2 findings
```

差別:

| 情境 | 用 idd-update | 用 idd-issue multi-finding mode |
|------|--------------|-------------------------------|
| 純 phase sync(verified → closed)N 個 issue | ✅ batch mode | overkill |
| 從 source 文件分流多 finding,部分 update Current Status / 部分 comment / 部分 new | 5+ 次 invoke + 失 audit trail | ✅ 一次 invoke + Stage 2 picker 選 routing intent `update status` |

`update status` intent 內部仍 call `idd-update` 邏輯(reuse 現有 implementation),audit trail 串接 idd-issue 的 jsonl run log。

完整 multi-finding mode 契約見 `idd-issue` SKILL.md `## Multi-finding source mode` 段落。

## 設計

Issue body 分為兩個區域：

```markdown
## Problem            ← 不動（原始記錄）
## Type               ← 不動
## Expected           ← 不動
## Actual             ← 不動
## Impact             ← 不動

---

## Current Status     ← idd-update 管理這塊
```

**Managed zone = `## Current Status` heading 到 body 結尾**（含其上**緊鄰**的 `---`，若有）。這塊以外的所有內容 = 永遠不改。

> ⚠️ Managed zone 錨在 `## Current Status` **heading**，**不是**「第一個 `---`」。`---` 在 IDD body 語意不唯一 —— `/idd-issue` 的 parking-lot seed 會在第一個 `---` **下**放 audit blocks（`### Clarity Surface` / `### Linked-Context Siblings`）而非 Current Status。錨在 `---` 會誤刪這些 audit（#178）。只有 `## Current Status` heading 是 unambiguous 的錨。

## Configuration

按 [config-protocol](../../references/config-protocol.md) 解析 target repo:

- `--repo owner/repo` flag → per-invocation override
- Walk-up `.claude/issue-driven-dev.local.json`(`scripts/find-idd-config.sh`:只找 cwd 所在 repo 自己的設定)
- Path / git predicates 自動匹配

**Group/predicate 行為**:`idd-update` 操作既存 issue,只用 path/git 類 predicate。Group config 會 fall through 到 primary repo。

## Execution

### Step 0: Bootstrap Stage Task List（強制)

**在動任何事之前**先用 `TaskCreate` 為這個 stage 建 todo list,確保每個 sub-step 都被追蹤:

```
TaskCreate(name="read_issue", description="Step 1 的 read-issue 區塊：取 title/state/labels 與分頁的 comments（正文由 Step 5 自己讀，#345）")
TaskCreate(name="determine_phase", description="掃 comments 標題（Diagnosis / Implementation Plan / Meeting Plan / Implementation Complete / Verify / Closing Summary）推斷 phase")
TaskCreate(name="extract_key_info", description="從 comments 提取 Key Decisions / Scope Changes / Blocking / Related Commits 四類")
TaskCreate(name="assemble_current_status", description="組 ## Current Status 區塊 markdown（Phase / Last updated / body 已有的 `**PR**:` 行照抄 / 四類分節）")
TaskCreate(name="update_body", description="gh issue edit：body 有 ## Current Status → 替換該 heading（含其上緊鄰 ---）到結尾；無則 append 新區塊（保留全部既有內容，不論幾個 ---）(category: bounded-section-replace, scope: \"## Current Status\")")
TaskCreate(name="report_update", description="輸出 ✓ Issue #NNN status updated → {phase}（取代原 Step 6「靜默完成」的 silent path）")
```

完成每一步立即 `TaskUpdate → completed`。**靜默完成 = 違規**。**TaskCreate 清單 = 真實的步驟清單；任何寫在 skill 裡但沒列進 TaskCreate 的步驟，都視為 skill 的 bug，必須補進 Task 清單。**

特別提醒：原 Step 6 的「靜默完成」設計本意是「不打擾 caller」，但**「不輸出 = 不可見 = 沒人發現是否真的跑完」**。新的 `report_update` task 確保即使被其他 skill 呼叫，task list 仍會記錄完成狀態 — 這是「`idd-close` 的 Auto-Update 漏跑」這類 bug 的根因之一。

---

### Step 1: 讀取 Issue 完整資訊

正文只供閱讀（Step 4 保留 `### Tasks` 用）；寫回的正文由 Step 5 在同一個呼叫裡重讀（#345）。

```bash
# >>> read-issue
# JSON 只交給 gh 的 --jq：zsh 的 echo 把跳脫的 \n 變成換行，echo 管線送給 jq 會失敗、變數變空（#345）
case "${NUMBER:-}" in ''|0*|*[!0-9]*) echo "✗ Step 1: NUMBER '${NUMBER:-}' is not an issue number" >&2; exit 1 ;; esac
[ -n "${GITHUB_REPO:-}" ] || { echo "✗ Step 1: GITHUB_REPO is empty" >&2; exit 1; }
gh api "repos/$GITHUB_REPO/issues/$NUMBER" --jq '({title, state: (.state | ascii_upcase), labels: [.labels[].name]} | tojson), "--- body (read only) ---", (.body // ""), "--- comments ---"' \
  || { echo "✗ Step 1: could not read #$NUMBER" >&2; exit 1; }
# 分頁：`--json comments` 只回最舊的 100 則
gh api "repos/$GITHUB_REPO/issues/$NUMBER/comments" --paginate --jq '.[] | {author_association, body}' \
  || { echo "✗ Step 1: could not read the comments of #$NUMBER" >&2; exit 1; }
# <<< read-issue
```

`--- comments ---` 之後一行一則 comment。`comments` 的每一則都帶 `authorAssociation`（REST 叫 `author_association`）。Step 2 的 Meeting Plan 那一列要用它（#386）。

### Step 2: 判斷當前 Phase

從 comments 中推斷 issue 目前所在階段：

| 最後的 comment 類型 | Phase |
|---------------------|-------|
| 無 comment | `created` |
| Diagnosis | `diagnosed` |
| Implementation Plan | `planning` |
| Meeting Plan | `planning` |
| Plan Aborted（`idd-plan` 的計畫被拒絕或中止，#500）| `diagnosed` |
| Implementation Complete | `implemented` |
| Verify (PASS) | `verified` |
| Verify (FAIL / findings) | `needs-fix` |
| Closing Summary | `closed` |

Meeting Plan 那一列只算作者是 OWNER / MEMBER / COLLABORATOR 的 comment（#386，見下）。

判斷依據：掃描 comments 中的 `## Diagnosis`、`## Implementation Plan`、`## Meeting Plan`（type=meeting 的計畫，heading 以 `## Meeting Plan` 開頭即命中，#383）、`## Plan Aborted`（只算作者是 OWNER / MEMBER / COLLABORATOR 的 comment；它之前的計畫不再算數，phase 回到 `diagnosed`，不是 `needs-fix`，#500）、`## Implementation Complete`、`## Verify`、`## Closing Summary` 標題。**比對大小寫不敏感、1-6 個井號、井號與字之間的裝飾字元（emoji）**（#295）—— 這些 heading 全部由 LLM 依模板生成、寫入端沒有任何 normalization，所以 `## Closing summary` 這類漂移是預期而非例外；此處硬要求大小寫只會讓 phase 停在舊值，而 phase 停在舊值正是 `idd-close` Step 6 存在的理由。

**比對維持寬鬆（`present_re` 那一側），但 `Closing Summary → closed` 這一條額外要求 issue 的 GitHub `state` 真的是 `CLOSED`。**

> **上一版在這裡過度矯正了，而且是我自己造成的回歸。** 當時把五個 heading 全部改用嚴格的 `lead_re`（必須是 comment 首行、不得帶 blockquote 前綴），理由是「phase 是正面斷言，寬鬆比對會讓一則**引用**模板的 comment 把還開著的 issue 推成 `closed`」。那個顧慮是真的 —— 但那個修法**打掉了 `#295` 自己量到的真實案例**：43 張 closed issue 的 11 個誤報裡，有一個正是「summary 併進 Implementation Complete 那一則」。真 summary 併在別的 comment 中間，`lead_re` 看不到，phase 就永遠停在 `implemented`。而 phase 停在舊值，正是這一步存在的理由。
>
> 更糟的是，它跟上面那句「硬要求大小寫只會讓 phase 停在舊值」**直接矛盾**——我留著那句話，同時引進了另一條讓 phase 停在舊值的路。
>
> 真正的判準不是「比對要多嚴」，而是**這個正面斷言有沒有獨立證據**。`closed` 的權威來源不是某個 heading 長什麼樣，是 GitHub 自己的 `state` 欄位——免費、精確、無法被 comment 內容偽造。所以：
>
> - **引用造成的偽 `closed`**：issue 還開著 → `state != CLOSED` → 擋掉。這是原本要防的那個 harm，防住了。
> - **併進 IC 的真 summary**：issue 已關 → `state == CLOSED` → phase 正確推到 `closed`。回歸修好了。
>
> 其餘五個 heading（Diagnosis / Implementation Plan / Meeting Plan / Implementation Complete / Verify）沒有對應的權威狀態欄位，維持寬鬆比對：它們推錯的代價是 phase 顯示錯（良性、下一次 sync 會更正），不是宣告一張開著的 issue 已結案。

**`Meeting Plan → planning` 這一條只認受信任帳號寫的 comment（#386）。** `authorAssociation` 不是 `OWNER` / `MEMBER` / `COLLABORATOR` 的 comment，即使 heading 是 `## Meeting Plan`，也**不算** Meeting Plan：跳過它，phase 由其餘 comment 決定。

> 這一條和其他四個 heading 的差別在下游。`planning` 寫進 body 之後，`idd-list` 對 `type=meeting` 的 issue 會把下一步從 `/idd-plan` 換成 `/idd-close`；`idd-close` 的 meeting gate 掃的也是 Meeting Plan。Public repo 上任何帳號都能留言，所以一則外部帳號貼的 `## Meeting Plan` 不該能把 phase 推到 `planning`。actionability gate 讀 `## Diagnosis` 時用的是同一個名單。
>
> 沒有 `authorAssociation` 可讀時（例如 comments 是從別的來源拿到的、沒有這個欄位），當成不受信任：寧可 phase 停在 `diagnosed`、下一步多建議一次 `/idd-plan`，也不要讓 `idd-list` 因為一則來源不明的 comment 建議 `/idd-close`。
>
> 其餘 heading（Diagnosis / Implementation Plan / Implementation Complete / Verify）在這一步仍然不看作者，維持原樣；要不要一併加上作者條件，留在 #386 討論。

> **本步是這個 marker 的寫端 reader（#295 family-wide scope 的第 6 個）**。它**不做**四分類分流。分類的 normative source 是 [`scripts/check-closed-without-summary.sh`](../../scripts/check-closed-without-summary.sh)，消費者是 `--audit-closes` 與 `--retroactive`。

#### Authoritative source resolution (v2.73.0+, #150)

當需要從 body 讀取 Tasks / Checklist 作為 phase derivation 上下文(罕見:phase 推斷因 comment 結構模糊 fall back to body),套用 [`rules/append-vs-modify.md`](../../rules/append-vs-modify.md) 的 `authoritative_source` priority order:

```
authoritative_source = first_exists([
  "## Implementation Complete > ### Checklist",
  "## Current Status > ### Tasks",
  "## Todo" | "## Tasks" | "## Checklist"
])
```

無 authoritative_source → fall back 掃所有 sections(legacy issue 行為);此 fallback 保留 backward compat。

### Step 3: 從 Comments 提取關鍵資訊

掃描所有 comments，提取：

1. **Key Decisions**（每次重建，見鐵律）：策略改變、重要發現、scope 調整；被 errata comment（`<!-- idd:comment type=errata ... target-comment=<id> -->`）更正的那則 comment 裡、被它推翻的決定不列入，改列 errata 給的正確結論
   - 從 diagnosis 的 Strategy 區塊
   - 從 implementation 中的 scope 說明
   - 從 verify 的 findings

2. **Scope Changes**：跟原始 issue 不同的地方
   - 新增的需求
   - 移除的需求
   - 調整的做法

3. **Blocking**：下一步動不了的原因，而且在程式之外。只有這兩種（封閉列舉，不得類推）：
   - 等待使用者確認的問題
   - 依賴其他 issue、上游的修正或外部條件。最新 Diagnosis 的 `### Existing work` 有「工作在 #M 的分支上」那一行時（#755），照這個寫法寫一條 `- 工作在 #M 的分支上`（`/idd-all` 靠這個寫法認出 #M，後面可以加括號說明）；#M 關閉之後拿掉

   verify 沒通過的 findings **不寫在這裡**，寫進 `### Open verify findings`：actionability gate 把 `### Blocking` 當成外部阻擋，寫進來的話要修它們的下一輪 `/idd-implement` 會被擋下（#445）。close 之前才需要的條件（例如要在實機上看一次）也寫在那裡，句尾註明「close 之前」。只有報告 Action 是 `Needs decision` 的列兩邊都寫：它等使用者決定。

   **沒有阻擋時只有一種寫法（#336）**：剛好一行 `- (none)`。要說明就寫在它的下一行，不加清單記號（`-`、`*`、`+`、`1.`）；不寫成 `- (none — 已關閉)`、`- none`、`（無）` 這些樣子。舊正文裡的這類寫法不照抄，這次就寫成 `- (none)`。有阻擋時每個原因一個 bullet，不留 `- (none)`。Step 5 寫回之前用 gate 的 helper 檢查，不符就不寫。

4. **Related Commits**：引用此 issue 的 commits

```bash
# 有邊界的比對（#348）：`#10` 不會找到 `#107` 或 `owner/repo#10`
REF_RE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-ref.py" "$NUMBER") || { echo "✗ Step 3: '$NUMBER' is not an issue number" >&2; exit 1; }
git log --oneline -E --grep="$REF_RE" | head -10
```

### Step 4: 組裝 Current Status 區塊

```markdown
---

## Current Status

**Phase**: {phase}
**Last updated**: {YYYY-MM-DD} by {which idd-* skill}
{`**PR**:` 行 —— **僅在** body 的 Current Status 已有這種行時出現，有幾行抄幾行，逐字照抄；否則整行省略。見下方。}

### Key Decisions
- {decision 1}
- {decision 2}

### Scope Changes
- {change 1, or "(none)"}

### Blocking
- {blocker 1；沒有阻擋時這一節只寫一行 `- (none)`，見 Step 3 第 3 點}

{### Open verify findings —— **僅在**最新一輪 verify 沒通過時出現，一列一項（報告的列號、嚴重度、一句話，附報告連結）；
 之後有一輪 verify 通過（phase 是 verified 或 closed）才整節拿掉；修正中、還沒重新 verify 時留著。見 Step 3 第 3 點。}

{### Tasks —— **僅在**給了 --tasks-file 或 body 已有此小節時出現；否則整節省略。
 見下方「### Tasks 小節」。**不得**照本模板無條件輸出——那會製造一個假的
 authoritative source，讓 gate 對一份不存在的 checklist 放行。}

### Commits
- `{hash}` {message}
```

#### `**PR**:` 行：已有的照抄（#871）

開工前的檢查（`scripts/check-existing-work.sh`）讀 `## Current Status` 裡的 `**PR**:` 行，知道這張 issue 已經有哪個 open PR 在處理（證據 E7）。這個區塊是整段替換，漏抄這一行，下一次檢查就看不到那個 PR，同一件事可能再做一次。

- Step 1 讀到的 body 裡，`## Current Status` 底下、下一個 `#`／`##` 標題之前以 `**PR**:`（或全形冒號，前面可有清單符號）開頭的行，有幾行抄幾行，逐字照抄：後面的說明、刪除線與 HTML 註解也照抄，不改寫、不更新、不刪。code fence 裡的不算。放在 `**Last updated**` 之後、第一個 `###` 小節之前。
- body 沒有就不寫：本 skill 不自己加這一行，也不從 comments 推測。
- 不必清掉過時的：點名的 PR 合併或關閉之後就不算證據。要改或拿掉由使用者決定。

#### `### Tasks` 小節：priority 2 的 producer（#290）

`## Current Status > ### Tasks` 是 `authoritative_source` 優先序的**第二層**（見
[`rules/append-vs-modify.md`](../../rules/append-vs-modify.md)）。在 #290 之前它**沒有任何
producer**——三個 consumer 讀它，卻沒有 skill 寫它，於是優先序實務上塌縮成「只有第一層」，
而第一層只有 `idd-implement` Step 5a 產生。**任何繞過 `idd-implement` 的路徑因此沒有
authoritative source**，fallback 去掃 pre-implementation 的 Strategy checkbox。

本小節是那個 producer。

**`--tasks-file <path>`（選填）**：指向一個含 checkbox 行的 markdown 檔（例如外部
spec-driven 工具維護的任務清單）。給定時，把該檔的 checkbox 行逐行複製進 `### Tasks`，
保留 `[ ]` / `[x]` / `[~]` / `[-]` 標記與原文。

**路徑從何而來**：由**呼叫端查詢外部工具取得**，不由任何一方從「change 名稱 ＋ 目錄慣例」
組出。組路徑只是把佈局知識換個位置，對方改佈局會**靜默失效**。本 skill 只知道「一個含
checkbox 的檔案」，樹內不出現任何外部工具的目錄名。

##### 圍籬：路徑必須落在當前 git toplevel 之內（normative）

給了 `--tasks-file` 就執行這一段。兩個值都是路徑：值裡的單引號寫成 `'\''`（[`self-contained-blocks.md`](../../references/self-contained-blocks.md)）。區塊以 1 結束＝有值沒填：填好重跑。路徑被拒絕時照樣以 0 結束，原因印在 stderr，這一次視同未給 flag。只採用它印出來的那個路徑（`→ --tasks-file 採用：…`）；沒有這一行就沒有檔案可用。

```bash
CWD='<CWD>'; TASKS_FILE='<TASKS_FILE>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" dir="$CWD" || exit 1
case "$TASKS_FILE" in
  ''|*'<'*|*'>'*) echo "✗ --tasks-file：沒有填路徑（TASKS_FILE was not filled in），圍籬沒有檢查任何東西" >&2; exit 1 ;;
esac
RAW="$TASKS_FILE"; TOP=""              # 訊息要印**使用者給的**值，不是解析後的；控制字元印成 ?，不多出一行
refuse() { printf '✗ --tasks-file 拒絕採用：%s\n    給定路徑：%s\n    當前 toplevel：%s\n' \
             "${1}" "${RAW//[[:cntrl:]]/?}" "${TOP:-<無法解析>}" >&2; TASKS_FILE=""; }

# (1) toplevel 解析失敗 → **fail-closed**。少了這一步，TOP="" 會讓 pattern 變成
#     `/*`，任何絕對路徑都通過——圍籬整個失效。
TOP=$(git -C "$CWD" rev-parse --show-toplevel 2>/dev/null) || TOP=""
[ -z "$TOP" ] || TOP=$(cd "$TOP" 2>/dev/null && pwd -P) || TOP=""      # 與 ABS 同樣 physical，避免 symlink checkout 誤拒；`cd ""` 會留在原地，空的不要送進去
[ -n "$TOP" ] || { refuse "無法解析當前 git toplevel"; }
case "$TASKS_FILE" in *[[:cntrl:]]*) refuse "路徑裡有控制字元（例如換行）" ;; esac

# (2) 必須是**可讀的一般檔案**——目錄（例如 toplevel 本身）不是 checklist
[ -n "$TASKS_FILE" ] && [ -f "$TASKS_FILE" ] && [ -r "$TASKS_FILE" ] \
  || { [ -n "$TASKS_FILE" ] && refuse "不是可讀的一般檔案"; }

# (3) **整條路徑**（含最後一段）都要解析 symlink。只解析 dirname 會被
#     `ln -s /別處/tasks.md "$TOP/link.md"` 繞過——ABS 看起來在樹內，讀取卻落在樹外。
if [ -n "$TASKS_FILE" ]; then
  ABS=$(readlink -f "$TASKS_FILE" 2>/dev/null || python3 -c 'import os,sys;print(os.path.realpath(sys.argv[1]))' "$TASKS_FILE")
  case "$ABS/" in
    *[[:cntrl:]]*) refuse "解析後的路徑裡有控制字元（例如換行）" ;;
    "$TOP/"*) : ;;                     # 通過
    *) refuse "落在當前工作樹之外" ;;   # 不 emit，但**不中止** idd-update 其餘工作
  esac
fi
[ -z "$TASKS_FILE" ] || printf '→ --tasks-file 採用：%s\n' "$ABS"
```

三道各有其失敗模式，缺一不可：**(1) 缺了會 fail-open**（最嚴重——圍籬看起來在但形同虛設）；
**(2) 缺了**會把目錄當檔案讀；**(3) 只解析 dirname** 會被最後一段的 symlink 繞過。

**為何是必要而非防禦性過度**：外部工具的 change registry **不一定 cwd-scoped**。實測有
回傳**同一 repo 另一個 git worktree** 路徑的情形——worktree 共用 `.git` 但 toplevel 不同，
所以這個檢查抓得到。若原樣採用，gate 會讀另一個工作樹的完成狀態。

方向是最壞的那種：另一工作樹的清單若全部完成，**一個沒做完的 issue 會通過 close gate**。
修一個假陰性（該過不過）卻引入假陽性（不該過卻過）——**後者嚴重得多**，因為前者會被人擋下
（被擋住的人會抱怨），後者不會（沒人會發現 gate 放行了不該放的）。

**拒絕時必須印出兩個路徑**：只說「拒絕」會讓使用者分不出這是設定錯誤還是真的越界。

##### 未給 flag 時 **MUST 保留** body 既有的 `### Tasks`（normative）

本 skill 的 managed zone 是「`## Current Status` 到結尾**整段替換**」。若「未給 flag ＝ 不
輸出」，則**下一次**任何不帶 flag 的 idd-update 都會把先前寫入的 `### Tasks` 抹掉——
authoritative source 消失，chain 又塌回去。

這不是理論風險，是**本 pipeline 的既定流程**：

```
Phase 3b.5  idd-update --tasks-file   → 寫入 ### Tasks           ✓
Phase 4     idd-verify 的 Auto-Update → idd-update（無 flag）→ 整段重建、被抹掉  ✗
```

所以規則是：

| 情形 | 行為 |
|---|---|
| 給了合法 `--tasks-file` | 由該檔**重建** `### Tasks` |
| **未給 flag，但 body 已有 `### Tasks`** | **逐字保留既有內容**（不重建、不刪除）|
| 未給 flag，body 也沒有 | 不 emit |
| 路徑不存在 / 不可讀 / 越界 / 零個 checkbox 行 | **視同未給 flag**——套用上面兩列（有就保留，沒有就不 emit）|

最後一列的關鍵：**拒絕一個壞路徑不得順帶刪掉一份好的既有 checklist**。

不 emit（而非 emit 空節）的理由：依 canonical 定義，heading 在而項目數為 0 **不會 resolve**，
兩者在 gate 層等價。選擇不 emit **不是可讀性偏好**——一個空的 `### Tasks` 出現在 issue 上，
讀的人會問「這是壞了還是本來就沒有」，那是需要解釋的雜訊。不製造它。

Step 5 的區塊從 `NEW_STATUS` 讀這裡組好的區塊：在同一次 Bash 呼叫裡先 `NEW_STATUS=$(cat <<'IDD_STATUS'` …（上面的區塊，以 `---` 開頭）… `IDD_STATUS` 換行接 `)`，再跑 Step 5 的區塊。

### Step 5: 更新 Issue Body

Managed zone 錨在 **`## Current Status` heading**，**不是**第一個 `---`。依 body 現狀走兩分支：

**沒有寫入權（#364）**：區塊問 `target-place.py access`；不是 `write` 就寫本機紀錄、正文不改，Step 6 照樣回報。

**Branch A — body 已有 `## Current Status`**：從該 heading 起（含其上**緊鄰**的 `---`，若有）到 body 結尾，整段替換為新的 Current Status 區塊。`## Current Status` 以上的所有內容（原始記錄 + 任何 audit blocks）**逐字保留**，只有一個例外：接合處一律是一個空行（見下方接合規則）。排在它**後面**的 audit block 也保留，移到新區塊上方（#791；封閉列舉，只有 `### Clarity Surface`、`### Linked-Context Siblings`、`### Chain pre-flight` 開頭的三種，不得類推；其他 `###` 小節隨舊狀態換掉）。

**Branch B — body 無 `## Current Status`**：把新區塊接在 body 結尾，**保留所有既有內容**，不論 body 有幾個 `---`、`---` 下是什麼。

**接合規則（兩個分支都一樣，#413）**：先去掉 body 結尾的換行，再以 `\n\n` 接上 Step 4 組好的區塊（以 `---` 開頭）。body 的最後一行絕不能直接接著 `---`：CommonMark 會把「段落的最後一行＋`---`」讀成 setext 標題，之後 `/idd-edit --correct` 就拒絕更正 Current Status 上一節。GitHub 網頁編輯的 body 常常沒有結尾換行，經過 `$(...)` 取得的 body 更是一律被刪掉結尾換行，所以不能依賴 body 自帶換行。Branch A 照同樣規則重接。舊版 Branch B 寫出的 setext 形狀（本 repo 有 23 個）保留原樣：只看正文分不出那是舊版接錯的，還是人寫的標題，不得自行改動正文。正文有兩個以上 `## Current Status`、`## Current Status` 之後還有 `#`／`##` 標題（IDD 寫的區塊只有 `###` 小節）、要保留的部分有 HTML（單行且完整的 `<!-- … -->` 除外，`/idd-edit --correct` 會留下這種標記）、或有單獨的 CR 時，不寫入，留給人處理。

```bash
# NEW_STATUS = Step 4 組好的區塊（以 `---` 開頭）。這段要在同一個 Bash 呼叫裡跑完：shell 狀態不跨呼叫（#414），
# 所以 body 在這裡讀、讀取失敗就停 —— 沿用前一個呼叫的 BODY 會是空字串，接上去等於把整個 issue 覆蓋成只剩
# Current Status（verify r1）。
case "${NUMBER:-}" in ''|0*|*[!0-9]*) echo "✗ idd-update Step 5: NUMBER '${NUMBER:-}' is not an issue number (shell state lost?) — body not changed" >&2; exit 1 ;; esac
[ -n "${GITHUB_REPO:-}" ] || { echo "✗ idd-update Step 5: GITHUB_REPO is empty (shell state lost?) — body not changed" >&2; exit 1; }
[ -n "${NEW_STATUS:-}" ] || { echo "✗ idd-update Step 5: NEW_STATUS is empty (shell state lost?) — set it from Step 4 and re-run; body not changed" >&2; exit 1; }
# #336: the gate reads ### Blocking; "nothing blocks" is written one way (Step 3), so that no spelling has to be guessed
. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/actionability.sh" || { echo "✗ idd-update Step 5: missing ${CLAUDE_PLUGIN_ROOT}/scripts/lib/actionability.sh — body not changed" >&2; exit 1; }
idd_blocking_written "$NEW_STATUS" || { echo "✗ idd-update Step 5: correct ### Blocking in NEW_STATUS (the reason is above) and run this block again; body not changed" >&2; exit 1; }
BODY=$(gh api "repos/$GITHUB_REPO/issues/$NUMBER" --jq '.body // ""') \
  || { echo "✗ idd-update Step 5: could not read the body of #$NUMBER (gh's message above) — body not changed" >&2; exit 1; }
# #364: no write access → the block goes to the local record (references/third-party-target.md), not into the issue.
UPDATE_ACCESS=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" access --repo "$GITHUB_REPO") || UPDATE_ACCESS=third-party
if [ "$UPDATE_ACCESS" != write ]; then
  RECORD=$(printf '%s\n' "$NEW_STATUS" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" record --repo "$GITHUB_REPO" --number "$NUMBER" --name current-status.md) \
    || { echo "✗ idd-update Step 5: 對 $GITHUB_REPO 沒有寫入權，本機紀錄也沒有寫成（原因見上）— 正文沒有改" >&2; exit 1; }
  echo "→ #$NUMBER 的 Current Status 寫在本機：${RECORD}（對 $GITHUB_REPO 沒有寫入權，正文沒有改）"
  exit 0
fi
# The body is read as CommonMark by scripts/lib/current_status_splice.py (the parser the plugin pins): the anchor is the first
# level-2 heading `Current Status`; what is above it is kept verbatim, joined with one blank line (#413). When the joined
# block would not be such a heading of its own, or the kept part has HTML or a lone CR (where GitHub ends an HTML block
# cannot be told from CommonMark), nothing is written: the one-line `<!-- idd:edit … -->` markers of
# /idd-edit are fine. Below the heading it writes a seal, `<!-- idd:status sha256=… -->` (#350): /idd-all sees by it
# whether something else changed the block since. When the block it replaces was changed, a second line says so,
# `<!-- idd:status-changed sha256=… -->`: a Diagnosis from before that change no longer holds. Never write or copy either line yourself.
if ! UPDATED_BODY=$(printf '%s\n' "$BODY" | IDD_NEW_STATUS="$NEW_STATUS" python3 "${CLAUDE_PLUGIN_ROOT}/scripts/lib/current_status_splice.py"); then
  echo "✗ idd-update Step 5: the Current Status block could not be joined to the body of #$NUMBER (the reason is above: a code block or an HTML comment the body leaves open, HTML above Current Status, or a lone carriage return) — body not changed; a person looks at the body" >&2
  exit 1
fi
# Send in this same call — UPDATED_BODY does not survive into another Bash call (#414).
# （#226）egress 經 gh-egress.sh 派送：$SCRUB_LEVEL 依 rules/privacy-scrubbing.md 解析
# （third-party=enforce / own-public=warn / private=light），派送前先跑 LLM 隱私自審；
# 有 @mention 時另帶 --mention-attested（rules/tagging-collaborators.md 5-step 後）。
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$NUMBER" --repo "$GITHUB_REPO" --body "$UPDATED_BODY" --scrub-attested "$SCRUB_LEVEL"
```

> **為何不錨在第一個 `---`（#178）**：`/idd-issue` 的 parking-lot seed 在第一個 `---` 下放的是 **audit blocks**（`### Clarity Surface` / `### Linked-Context Siblings`），不是 Current Status。錨在「第一個 `---` 以下全替換」會**靜默刪掉**這些 audit。`---` 在 IDD body 語意不唯一（既分隔 original/audit，也分隔 audit/status），不能當 managed-zone 的唯一錨。
>
> **Backward-compat**：既有「`---` 緊鄰 `## Current Status`」的 body，Branch A 與舊「replace below first `---`」產出**同結果**。只有「多個 `---`、audit 夾在中間」的 body 行為改變 —— 那正是修復（舊邏輯誤刪、新邏輯保留）。Fix **strictly safer**：只保留更多、不刪更多。

寫回在上面同一段裡送出（經 `gh-egress.sh edit`）：接合結果只活在那一個 Bash 呼叫裡。

### Step 6: Report Update

無論是被其他 skill 呼叫還是單獨呼叫，**必須**輸出至少一行 task 完成證據：

```
✓ Issue #NNN status updated → {phase}
```

這是 task tracking 的硬性要求 — 沒有輸出 = task list 看不到結束 = 等同沒跑（這正是 2.18.x 之前 idd-close Auto-Update 漏跑的根因）。

**模式差異**：

- **被其他 skill 自動呼叫**（idd-diagnose / idd-implement / idd-verify / idd-close 等的 Step N Auto-Update）：只輸出上面那一行作為 noise minimum，不顯示完整 Current Status 區塊內容
- **單獨呼叫**（使用者說要同步現況）：除了那一行外，額外顯示完整的新 Current Status 內容讓使用者看清楚改了什麼

**禁止靜默**：不論呼叫情境，「不輸出任何訊息然後直接 return」是違規。任務追蹤必須有可見證據。

## 被其他 Skills 呼叫

每個 idd-* skill 在最後一步呼叫 idd-update：

```
# 在 idd-diagnose 結尾
→ idd-update #NNN（自動，phase = diagnosed）

# 在 idd-plan 結尾（v2.36.0+ Plan tier）
→ idd-update #NNN（自動，phase = planning，標示「Plan tier approval gate 已通過」）

# 在 idd-implement 結尾
→ idd-update #NNN（自動，phase = implemented）

# 在 idd-verify 結尾
→ idd-update #NNN（自動，phase = verified 或 needs-fix）

# 在 idd-close 結尾
→ idd-update #NNN（自動，phase = closed）
```

## 單獨呼叫

本 skill 不在 `/` 選單（`user-invocable: false`，#457），使用者打 `/idd-update` 不會執行。需要在別的 skill 之外同步時，由 Claude 呼叫，不要叫使用者自己跑：

```
Skill(skill="issue-driven-dev:idd-update", args="#42")
Skill(skill="issue-driven-dev:idd-update", args="#42 --tasks-file <path>")   # 見 Step 4 的 ### Tasks 小節
```

用途：
- 使用者自己在 GitHub 補了 comments 之後，同步 body
- Issue 長時間沒動，重新整理現狀
- 修正 Current Status 中的過時資訊
- 為走「非 `idd-implement` 路徑」的 issue 補上 authoritative source（`--tasks-file`）

## 鐵律

- **永遠不改 `## Current Status` managed zone 以外的內容**（唯一例外：Step 5 的接合規則確保 managed zone 上方有一個空行，#413）。原始記錄 + audit blocks（`### Clarity Surface` / `### Linked-Context Siblings` 等）都是審計軌跡。錨在 `## Current Status` heading，**不是**第一個 `---`（`---` 語意不唯一，錨在它會誤刪 audit — #178）。
- **Key Decisions 每次重建**：每次執行都從 comments 目前的內容重新推導，不沿用上一版。來源被 `/idd-edit --correct` 就地更正的決定，下次執行就會消失；來源是別人的 comment、只能另貼 errata 的，由 errata 指名的決定在重建時排除（#351）。
- **簡潔**。每個 bullet 一行，不超過 100 字。
- **Phase 必須準確**。如果推斷不出來，標 `unknown` 並提醒使用者。
