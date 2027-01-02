---
name: idd-comment
user-invocable: false
description: |
  加 template-guided comment 到 GitHub issue。
  支援 decision/note/question/correction/link/errata/reply 7 個 types，強制 blockquote 原文、加 timestamp 與 metadata marker。
  Use when: 要記錄使用者決定、外部 context、開放問題，但這件事不值得走完整 diagnose/implement phase 時；
  reply type（#269）是 human-facing 逐點回覆——寫給 review 提出者等人類 collaborator 的 correspondence。
  支援 batch mode（v2.34.0+）：多個 #N 同步加同一段 comment（如 `#34 #36 --type note --body 'blocked by upstream'`）。
  防止的失敗：非流程性 decision 散落在 chat，未來無法追溯。
argument-hint: "#issue [#issue ...] --type=<type> [options] e.g. '#42 --type note --body ...' or '#34 #36 --type note --body ...' (batch)"
allowed-tools:
  - Bash(gh:*)
  - Read
  - Write
---

# /idd-comment — Template-guided issue comment

快速記錄決策、外部 context、未決問題到 issue，不用走完整 diagnose/implement phase。

> **Cloud session（#416）**：在 Claude Code 雲端 session（`CLAUDE_CODE_REMOTE=true`）裡，GitHub GraphQL 被封鎖；本 skill 的 bash 區塊只用 REST，照原文執行，**不要**自己改寫。對照與原因見 [`references/claude-code-remote-tools.md`](../../references/claude-code-remote-tools.md)。
>
> 不需要另外準備，也不需要換指令（#958）：Step 0.3 的區塊會裝好留言檢查要用的套件、讀出隱私等級。雲端只有下表的不同，封閉列舉，不得依性質相似類推：
>
> | 步驟 | 雲端 session |
> |---|---|
> | Step 0.3 | 有 `security` hold、讀不到 repo、套件裝不起來：印 `idd-comment stopped: …`，停下、不貼 |
> | Step 2.5、Step 4 的 @ 名單 | 讀 `repos/R/assignees`（`collaborators` 被擋）。名單只有 login，沒有姓名：用姓名找不到人時，請使用者給 login，不猜；給的 login 也要在名單裡。名單讀不到時不貼帶 @ 的留言 |
> | Step 2.7 | 附件不上傳：`$RECORD_FILE` 裡是檔名、大小、SHA-256，照樣原樣放進留言。回報說明檔案沒有留在 issue 上，要留請在本機附上。設定或 `--no-upload` 讓檔案只存本機時（#420），檔案跟著 container 消失，要在那之前另外存 |
> | Step 4 | 這個 session 有 hold、或隱私比對命中時，`gh-egress.sh` 拒絕（exit 17、16，#778）：把全文給人看，他同意後把**當時印出的**摘要值填進 `COMMENT_SHOWN`，用同一個檔再跑一次。`security` hold 與 credential 一律不貼 |
> | errata | 「切到另一個 GitHub 帳號再跑」在這裡做不到：請使用者用那個帳號回本機跑 |
> | reply 的 R2 | 新的 clone 可能只有一段歷史：先跑 `bash "${CLAUDE_PLUGIN_ROOT}/scripts/cloud-close-prep.sh" history`。以 3 結束時，找不到 commit 寫「沒有檢查」，不寫「沒有處理」 |
> | Step 7 | bookmark 只在這個 container 裡：請使用者把印出的 resume prompt 存下來 |
> | 要問使用者的地方 | 沒有回答等於沒有同意：不貼 |

## 核心原則

> 使用者的決定、外部 context、未決問題，都應該**留在 issue 裡**，不是 chat history。Comment 是 audit trail。

## Batch mode（v2.34.0+）

`idd-comment #34 #36 --type note --body 'blocked by upstream X'` 把同樣的 comment 套到多個 issue。每個 issue 仍各自 post 獨立 comment（不是合併、不是 cross-link），保留 per-issue audit trail。完整契約見 [batch-and-cluster.md](../../references/batch-and-cluster.md)。

實用情境：upstream 有變動波及多個 in-progress issue、同一個 advisor feedback 適用多個提案、宣告統一 deferral 原因。`--type=question` 也適合 batch（同一個未決問題影響多個 issue）。

## When to use `idd-issue` multi-finding mode instead（v2.55.0+）

如果你要做的是「**從一個 source 文件抽多個 findings,部分 comment 既存 issue、部分建新 issue**」(典型場景:transcript 有 10 個觀察點,5 個對應 #14/#17/#23 的補充、5 個是新主題),**不要**手動跑 `idd-comment` 多次,改用 `idd-issue` multi-finding mode:

```bash
idd-issue source.docx       # auto-trigger when source contains ≥2 findings
```

差別:

| 情境 | 用 idd-comment | 用 idd-issue multi-finding mode |
|------|---------------|-------------------------------|
| 已知對哪個 #N 加同一 comment(批次) | ✅ batch mode | overkill |
| 從 source 文件分流多 finding 到多個 destination | 5 次 invoke + 失 audit trail | ✅ 一次 invoke + jsonl run log + per-action footer |
| Mixed routing(new + comment + edit) | 不支援 | ✅ Stage 2 picker 對每筆選 routing |

完整 multi-finding mode 契約見 `idd-issue` SKILL.md `## Multi-finding source mode` 段落。

## 7 個 Types

| Type | 用途 | 必填 | 產出格式 emoji |
|------|------|------|--------|
| `decision` | 使用者/老師做的決定 | `--quote`, `--body` | 🎯 |
| `note` | 外部 context（meeting、paper、advisor feedback） | `--source`, `--body` | 📝 |
| `question` | 開放性待決問題 | `--body` | ❓ |
| `correction` | 修正外部 data / interpretation；也用於 issue 正文的錯誤 —— 正文不是你開的，或錯在不屬於任何標題的文字（`/idd-edit --correct` 改不到，`errata` 又需要 comment id，#351） | `--body` | 🔧 |
| `link` | 交叉引用其他 issue | `--target`, `--body` | 🔗 |
| `errata` | 更正既有 comment 的錯誤：你自己（目前登入的 gh 使用者）寫的就地更正（委派 idd-edit `--correct`），其他人（含 OWNER 與 bot）寫的、以及 verify 報告，另貼 errata | `--target-comment` ＋ 依作者（見 Step 2） | ⚠️ |
| `reply` | Human-facing 逐點回覆（給 review 提出者等人類 collaborator；v2.100.0+，#269） | `--points-from` | 🧑‍🏫 |

每個 type 都可以加 `--no-upload`：引用的外部訊息帶檔案時，檔案只留在這台機器，不上傳（Step 2.7，#420）。

## Configuration

按 [config-protocol](../../references/config-protocol.md) 解析 target repo:

- `--repo owner/repo` flag → per-invocation override(注意:`--target` 在 idd-comment 是「link 目標 issue」,不是 repo override)
- Walk-up `.claude/issue-driven-dev.local.json`(`scripts/find-idd-config.sh`:只找 cwd 所在 repo 自己的設定)
- Path / git predicates 自動匹配

**Group/predicate 行為**:`idd-comment` 只用 path/git 類 predicate(因為操作對象是已存在的 issue,沒有 title/labels 可評估)。Group config 會 fall through 到 primary repo。

## Execution

### Step 0: Bootstrap Stage Task List（強制)

**在動任何事之前**先用 `TaskCreate` 為這個 stage 建 todo list,確保每個 sub-step 都被追蹤:

```
TaskCreate(name="parse_args", description="Parse #NNN + --type + --body / --quote / --source / --target / --target-comment / --correction-file / --deadline / --mention / --no-upload / --resume-spectra 等 options")
TaskCreate(name="prepare_cloud_session", description="Step 0.3（#958）：跑 cloud-post-prep.sh。雲端 session 裡裝好留言檢查的套件並印出 SCRUB=；本機什麼都不印；非零結束就停下，不貼")
TaskCreate(name="detect_spectra_context", description="Step 0.7: 偵測是否從 spectra-discuss 中斷進來（--resume-spectra flag / --source 含 spectra-discuss / .claude/.idd/state/bridge.json 的 active_spectra_session（legacy fallback: .claude/state/idd-bridge.json）；repo 裡有開著的 change 不算 — 詳見 rules/spectra-bridge.md")
TaskCreate(name="validate_type_requirements", description="依 type 檢查必填欄位（decision 要 quote、note 要 source、link 要 target、errata 要 target-comment）")
TaskCreate(name="route_errata", description="（errata 專屬）validate-target --correct 解析 target comment 作者：你自己 → 委派 /idd-edit --correct（更正內容取自 --correction-file）、不 post；其他作者（含 OWNER 與 bot）與 verify 報告（#538）→ 只 post errata comment（Template: errata）")
TaskCreate(name="errata_pointer", description="（errata 專屬）就地更正被拒或寫入失敗（idd-edit exit 4）、改貼 errata 之後：提議 /idd-edit --prepend-note 指向 errata（走 idd-edit 的預覽與確認）；其他作者的 comment 不加")
TaskCreate(name="resolve_mentions", description="Step 1.5: 若有 --mention 或 body 含 @xxx，強制走 rules/tagging-collaborators.md 協定（gh api 取 collaborators → fuzzy match → AskUserQuestion fallback → 用 @login 不用 display name）")
TaskCreate(name="retain_attachments", description="Step 2.7（#415）：引用的外部訊息帶檔案時下載並交給 scripts/attach-upload.py；沒帶檔案直接標 completed")
TaskCreate(name="resolve_points_source", description="（reply 專屬，排在 build_comment_body 之前 — 順序是契約）--points-from 三層鏈解析：comment URL / `issue-body` → issue body Original text blockquote → fallback 要求使用者貼原文；verbatim，禁止 paraphrase（Reply drafting pipeline R1）")
TaskCreate(name="verify_before_claim", description="（reply 專屬，排在 build_comment_body 之前）每點宣稱已解決前 per-point 驗證證據：git log --grep 只是入口，找到的 commit / PR 須實際含處理『該點』的改動；無對應改動寫 open / pending（R2）")
TaskCreate(name="build_comment_body", description="按 type 對應 template 組 markdown（emoji header + blockquote + body + metadata marker），插入已驗證的 @login mentions。**reply 時本步即 pipeline R3（referent 錨定）**，consume 前兩步 resolve_points_source + verify_before_claim 的產物，故排在其後")
TaskCreate(name="calibrate_or_degrade", description="（reply 專屬，排在 build_comment_body/R3 之後）check-plugin-presence perspective-writer 命中 → calibration（不得改動錨定事實）；缺席 → 印安裝指令照 post（R4/R5 graceful degrade）")
TaskCreate(name="verify_mentions", description="post 前 grep body 的 @\\w+ 全部 cross-check 已驗證的 collaborator set；未驗證 token 直接 abort")
TaskCreate(name="post_comment", description="經 gh-egress.sh comment 派送（#226；--scrub-attested 依 rules/privacy-scrubbing.md 解析，mention 帶 --mention-attested），--body-file 避免 escape 問題；errata 的就地更正路徑不 post")
TaskCreate(name="report_result", description="輸出 ✓ Comment posted + URL；errata 的就地更正路徑改報 idd-edit 結果")
TaskCreate(name="auto_update_body", description="跑 /idd-update #NNN 同步 issue body Current Status（強制，常被漏；同 idd-close Step 6 模式）")
TaskCreate(name="spectra_bridge_resume", description="Step 7: 若 SPECTRA_BRIDGE_ACTIVE，寫 .claude/.idd/state/bridge.json bookmark + 輸出 ↩ Resume spectra-discuss 區塊；主題是空的就不寫、不印，改印一行提示（rules/spectra-bridge.md）")
```

完成每一步立即 `TaskUpdate → completed`。**靜默完成 = 違規**。**TaskCreate 清單 = 真實的步驟清單；任何寫在 skill 裡但沒列進 TaskCreate 的步驟，都視為 skill 的 bug，必須補進 Task 清單。**

特別提醒：**`auto_update_body` 不可省略**——`idd-comment` 的 comment 本身（例如 decision / correction）會改變 issue 的當前狀態，body Current Status 區塊必須同步。歷史上 idd-close 2.18.0 同樣的「Report + Auto-update 合在一個 Step」設計造成大量漏跑，於 2.18.1 修正。

**v2.32.0 新增**：`detect_spectra_context` / `resolve_mentions` / `verify_mentions` / `spectra_bridge_resume` 四個 task 對應兩個新規則 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md) 與 [`rules/spectra-bridge.md`](../../rules/spectra-bridge.md)。違反這兩個規則 = skill bug。

---

### Step 0.3: 雲端 session 的準備（#958）

知道 repo 之後、做別的事之前跑一次。本機什麼都不印，直接往下走。

```bash
GITHUB_REPO='<OWNER/REPO>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" repo="$GITHUB_REPO" || exit 1
bash "${CLAUDE_PLUGIN_ROOT}/scripts/cloud-post-prep.sh" --repo "$GITHUB_REPO" --for idd-comment || exit 1   # silent outside a cloud session
```

非零結束就停下，把最後一行告訴使用者，不貼任何東西。印出的 `SCRUB=` 就是這個 repo 的隱私等級（Step 2.7、Step 4 的 `<SCRUB>`），雲端不必再查；自審後認為要更嚴，可以填更嚴的。

### Step 0.7: Detect Spectra Context（v2.32.0+）

在 parse_args 完成後、validate 之前，依 [`rules/spectra-bridge.md`](../../rules/spectra-bridge.md) 偵測是否從 spectra-discuss 中斷進來：

```bash
SPECTRA_BRIDGE_ACTIVE=0
SPECTRA_TOPIC=""

# Signal 1: 顯式 flag
if [ -n "$RESUME_SPECTRA" ]; then
  SPECTRA_BRIDGE_ACTIVE=1
  SPECTRA_TOPIC="$RESUME_SPECTRA"
fi

# Signal 2: --source 含 spectra-discuss
if printf '%s\n' "$SOURCE" | grep -qi "spectra-discuss"; then
  SPECTRA_BRIDGE_ACTIVE=1
fi

# Signal 3: bookmark 已存在 — new path first, legacy fallback（#199; rule L116 契約）
BRIDGE_FILE=""
if [ -f ".claude/.idd/state/bridge.json" ]; then
  BRIDGE_FILE=".claude/.idd/state/bridge.json"
elif [ -f ".claude/state/idd-bridge.json" ]; then   # legacy fallback (#199)
  BRIDGE_FILE=".claude/state/idd-bridge.json"   # legacy fallback
  echo "ℹ Found legacy bridge at .claude/state/idd-bridge.json. Move to .claude/.idd/state/bridge.json."
fi
if [ -n "$BRIDGE_FILE" ]; then
  ACTIVE=$(jq -r '.active_spectra_session // false' "$BRIDGE_FILE" 2>/dev/null)
  if [ "$ACTIVE" = "true" ]; then
    SPECTRA_BRIDGE_ACTIVE=1
    # #524: bridge 檔有 topic 欄位時用它當主題；--resume-spectra 給的主題優先（使用者的原話）
    if [ -z "$SPECTRA_TOPIC" ]; then
      SPECTRA_TOPIC=$(jq -r 'if (.topic | type) == "string" then .topic else "" end' "$BRIDGE_FILE" 2>/dev/null)
    fi
  fi
fi
```

若 `SPECTRA_BRIDGE_ACTIVE=1` 而且 `SPECTRA_TOPIC` 不是空的，告訴使用者：「Detected spectra context. Will emit resume prompt at the end.」這樣使用者知道末尾要找 resume block。

`SPECTRA_BRIDGE_ACTIVE=1` 而 `SPECTRA_TOPIC` 是空的（只有 `--source` 這個訊號，或 bridge 檔沒有 `topic`）時，沒有主題可以接續：Step 7 不寫 bookmark、不印 resume prompt，只印一行提示（#524）。這時不要說末尾會有 resume block。

repo 裡有開著的 Spectra change **不是**訊號（#502）：它說的是 repo 的狀態，不是這次呼叫從哪裡來。這一步不執行 `spectra`。

對話脈絡也不是訊號（#525）：這一步只看上面三個訊號。從 spectra-discuss 的討論中途呼叫時，由使用者帶 `--resume-spectra="<主題>"`；執行 skill 的模型不從對話自己補上這個旗標。

### Step 1: Parse arguments

```
/idd-comment #NNN --type=<type> [options]
```

Options (視 type 而定)：
- `--body="..."` — 主要內容
- `--quote="..."` — 原文引用（decision type 必填）
- `--approve-merge=<verify 報告的 comment id>` — 這則 decision 是人決定合併那一份報告（#641，decision type 選用；只在人在這次對話裡說要合併它時用）
- `--without-cross-model` — 與 `--approve-merge` 一起用：人說的是沒有跨模型那一席也要合併（#890；只在他的話明講了這一點時用）
- `--source="..."` — 外部來源（note type 必填）
- `--target=#XX` — 目標 issue（link type 必填）
- `--target-comment=<id>` — 目標 comment ID（errata type 必填）
- `--scope whole-comment` / `--section="<heading>"` — 更正範圍（errata 的就地更正路徑，原樣轉交 idd-edit `--correct`）
- `--correction-file=<path>` — 更正後內容檔（同上，轉交 idd-edit 為 `--body-file`；path 安全檢查由 idd-edit 做）
- `--reason="..."` — 就地更正路徑不轉交給 idd-edit：`--correct` 不會把理由發佈到任何地方（標記只帶 backup id 與日期）
- `--deadline=YYYY-MM-DD` — 未決問題的期限（question type 可選）
- `--points-from=<comment-url|issue-body>` — 逐點來源（reply type 必填；值解析走 Reply drafting pipeline 的三層鏈）
- `--mention <login>[,<login>...]` — tag 人到 comment（**v2.32.0+**，強制走 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md)）
- `--mention-prompt` — 強制走 AskUserQuestion 從 collaborator menu 選（不嘗試 auto-resolve）
- `--resume-spectra="<topic>"` — 顯式宣告從 spectra-discuss 中斷進來（**v2.32.0+**，觸發 Step 7 resume prompt）

### Step 2: Validate type-specific requirements

| Type | 必填檢查 |
|------|---------|
| decision | `--quote` + `--body` 必存在 |
| note | `--source` + `--body` 必存在 |
| question | `--body` 必存在 |
| correction | `--body` 必存在 |
| link | `--target` + `--body` 必存在 |
| errata | `--target-comment` 必存在，再依作者分流（Template: `errata`）：你自己（目前登入的 gh 使用者） → `--scope whole-comment` 或 `--section` ＋ `--correction-file`（更正後內容；缺就問，不拿 `--body` 頂替）；其他作者與 verify 報告（#538） → `--body`（errata 說明） |
| reply | `--points-from` 必存在（`--body` 選填：per-point 處理說明素材） |

缺必填 → 用 AskUserQuestion 詢問。

### Step 2.5: Resolve Mentions（v2.32.0+）

若使用 `--mention` flag 或 body / quote / source 含 `@xxx`，**必須**遵循 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md) 的 5 步協定：

1. **Detect intent** — flag 或自然語言（"tag X" / "ping X" / "通知 X"）
2. **Fetch real list** — `gh api repos/$OWNER/$REPO/collaborators` + （若 org repo）`gh api orgs/$OWNER/members`；雲端 session 只讀 `repos/$OWNER/$REPO/assignees`（#958）
3. **Resolve** — fuzzy match against login + name field；唯一匹配直接用，否則 AskUserQuestion
4. **AskUserQuestion fallback** — 0 或 2+ 匹配時必選；options 用實際 collaborator list
5. **Verify** — post 前 grep `@\w+` token 全部 cross-check 已驗證 set；未驗證 token = abort

```bash
# Step 2 — 抓清單，印出 login 與 name。區塊自己帶值（#414）：換成這次的 repo，保留單引號
GITHUB_REPO='<OWNER/REPO>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" repo="$GITHUB_REPO" || exit 1
MENTION_LIST=collaborators
. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/cloud-session.sh" && idd_is_cloud_session && MENTION_LIST=assignees   # #958: a cloud session cannot read the other one
gh api "repos/$GITHUB_REPO/$MENTION_LIST" --paginate --jq 'map("\(.login)\t\(.name // "")") | .[]'
```

**禁止**：從訓練記憶、聊天歷史、git log 推測 @handle。API 失敗 = 取消 tagging（post comment 但不含 mention，並告訴使用者）。

### Step 2.7: Retain attachments（#415）

引用的外部訊息帶檔案時才做，不看 type。照 [`rules/process-attachments.md`](../../rules/process-attachments.md)〈外部來源帶來的檔案〉下載到 session 暫存，再呼叫：

```bash
CWD='<CWD>'   # issue 所在 repo 的 clone：設定 attachments_mode 從這裡讀，只存本機的檔案放這裡（#420）
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" dir="$CWD" || exit 1
RECORD_FILE=$(mktemp)   # $SCRUB_LEVEL 照 Step 4 解出；空的當成沒有寫入權
# --no-upload：使用者這次帶了 --no-upload 就填 yes，否則 no。沒填好 script 會停下，不上傳
IDD_CALLER=idd-comment python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/attach-upload.py" --repo "$GITHUB_REPO" --issue "$NUMBER" --scrub-level "$SCRUB_LEVEL" \
  --no-upload '<yes|no>' --cwd "$CWD" --public-policy skip --record-file "$RECORD_FILE" --file "<下載回來的 path>" --desc "<ASCII 描述>"
```

`uploaded` 行的 URL 寫進留言；`$RECORD_FILE` 有內容（未上傳，或只存本機）就原樣放進留言，標題與表格都不改寫；原因是公開 repo、或不知道這個 repo 的 `attachments_mode`（執行的資料夾不是它的 clone，#420）時，回報寫明使用者可以要求上傳。印出 `local` 行時（設定 `attachments_mode` 是 `local`，或帶了 `--no-upload`，#420），回報寫明檔案只在這台機器、git 不會備份，請使用者 commit `.gitignore` 與 manifest。exit 不是 0 就把 stderr 轉給使用者，不要拿掉旗標重跑。

### Step 3: Build comment body

#### Template: `decision`

```markdown
## 🎯 Decision

> **Original** (YYYY-MM-DD)：
> 「{quote}」

### 決定
{body_prose — 1-2 句陳述做了什麼決定}

### Rationale
{body_prose — 至少 1 段完整論述，解釋為何選這個方向 + 排除其他選項的理由}

### Related
{auto-detect: scan body for #XX references}

<!-- idd:comment type=decision date=YYYY-MM-DD -->
```

帶 `--approve-merge` 時，在 `### Related` 之前自成一段放上這個指令印出的那一行，**照抄，不自己寫**；以非零結束就不貼：

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/close-stage.py" approval-line --repo "$GITHUB_REPO" --issue "$N" --report "$REPORT_ID"
```

帶 `--without-cross-model` 時，同一個指令再加 `--without-cross-model yes --cwd '<那次 run 的 clone>'`。它只在 `verify-round.py` 記下「這一份報告只差跨模型那一席，因為額度用完」時印出那一行，無人值守的 run 還在時，或在雲端 session 裡，都不印。

`--quote` 必須是人說要合併的原話，**不得由 agent 代擬、改寫或從別的話推論**；他沒說，就不寫這種 decision。貼出後不要編輯：close stage 不讀改過的核准。

#### Template: `note`

```markdown
## 📝 Note

**Source**: {source}
**Date**: YYYY-MM-DD

### 論述
{body_prose — 至少 1 段 prose 解釋 note 的 context 與含義}

### Details (optional)
{bullets / tables 補充細節}

<!-- idd:comment type=note date=YYYY-MM-DD source="{source}" -->
```

#### Template: `question`

```markdown
## ❓ Open Question

{body}

**Deadline**: {deadline or "TBD"}

<!-- idd:comment type=question date=YYYY-MM-DD status=open -->
```

**問題有對象時要 @ 到人（#128）**：`--type=question` 的本質是**向某個人提問**。使用者原話：

> 「如果要問一個人問題，要在問題上自動tag他吧（diagonose除外，所以你要知道使用電腦的人是哪一個使用者）」

所以：問題若指向特定的人（body 出現某人的名字、或使用者在呼叫時說「問 X」），**必須**依 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md) 的五步協定 @ 到他的 GitHub login，並把 mention 放在問題本文裡（不是附在最後）。

**三條邊界**：

1. **`/idd-diagnose` 排除** —— 使用者明確排除了它。diagnose 是給自己看的分析，不是提問。
2. **不得從姓名猜 handle。** 這正是 tagging 協定存在的理由：`@JaneDoe` 猜錯會通知到無關的人，而 mention **無法撤回**。查不到就照協定走 AskUserQuestion，不要賭。
3. **不確定問題是對誰時，不 tag。** 沒有 mention 的 open question 只是少一個通知；tag 錯人是不可逆的打擾。

```
```

#### Template: `correction`

```markdown
## 🔧 Correction

### 論述
{body_prose — 至少 1 段完整論述，解釋 (1) 先前的錯誤 claim、(2) 為何錯了、
(3) 正確的理解是什麼、(4) 對後續決策的含義。避免通篇 bullets。}

### Supporting evidence (optional)
{tables / bullets / links — 支撐上面論述的具體數字、引用、圖表}

### Related (optional)
{cross-reference issues / commits / comments}

<!-- idd:comment type=correction date=YYYY-MM-DD -->
```

#### Template: `link`

```markdown
## 🔗 Cross-reference: {target}

{body}

See also: {target}

<!-- idd:comment type=link date=YYYY-MM-DD target={target} -->
```

#### Template: `errata`（依作者分流）

錯的內容留在原處，之後讀 issue 的 AI session 會照著做（#351）；所以能改的就地改，不能改的才另貼。先用 idd-edit 的 R5 helper 判定 target comment 作者：

一次 Bash 呼叫、一行指令，只帶字面值（新的呼叫裡沒有前面設的 shell 變數，#351 verify 第 8 輪）：`<TARGET_COMMENT>` 填 `--target-comment` 的數字 id（只有數字），`<REPO>` 填本 skill 解析出的 owner/repo（只有英數、`.`、`_`、`-` 與一個 `/`）；不符就不執行，改貼 errata。

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-edit-helper.py" validate-target '<TARGET_COMMENT>' '<REPO>' false --correct
```

依結束碼分流：

| 結束碼 | 作者 | 路徑 |
|---|---|---|
| 0 | 目前登入的 gh 使用者本人 | 就地更正（下方「你自己」） |
| 4 | 其他人，OWNER（由別人執行時）與 bot 也是 —— 別人的話是第三方原話（bot：#351 verify 第 2 輪；OWNER：2026-10-17 使用者決定）；或你自己貼的 verify 報告（第一行是 `## Verify: #N`，#538） | 只貼 errata（下方「其他作者」） |
| 其他（1 = 查不到目前的 gh 使用者、2 = 參數錯） | 無法判定 | 把 stderr 的原因告訴使用者，改貼 errata、不改原文：不猜是不是你的，但錯誤至少有一則指向正確內容的更正（#351 verify 第 4 輪） |

**verify 報告不論是誰貼的都不就地更正（#538）**：`/idd-all` 的 verify gate 只讀貼出後沒有被編輯過的報告，改一個字就讀成 `unparseable`，要重跑整輪 verify。所以上面的 helper 對你自己貼的報告也回 4：照「其他作者」的路徑另貼 errata（說明取自 `--body`，缺就問），報告不動，也**不**在它頂端加指標（那一樣是編輯）。

**你自己（目前登入的 gh 使用者） → 就地更正**（OWNER 不是你時，OWNER 寫的 comment 算其他作者；bot 也是；都走另貼 errata）：不 post 任何 comment（跳過 Step 2.5–4），委派 idd-edit；修改本身、預覽與回報（`--correct` 不問，#424）、歸檔舊版都由它執行。更正內容只取自 `--correction-file`；沒給就用 AskUserQuestion 要檔案路徑，**不得**拿 `--body` 當替換內容：

```
IDD_CALLER=idd-comment-errata \
  /idd-edit comment:{target-comment} --repo {GITHUB_REPO} --correct (--scope whole-comment | --section '{heading}') \
    --body-file '{correction-file}' --note '{一句話：現在正確的內容}'
```

指令不帶 `--reason`：`--correct` 不會把理由發佈到任何地方（它的標記只帶 backup id 與日期）。`{heading}` 是 comment 裡的標題文字（別人改得到），必須是一行 ATX 標題；含單引號時寫成 `'\''`。idd-edit Step 1 先照 shell 規則切開、再重新包，不會疊成兩層。

依 idd-edit 的結束碼收尾（#351 verify 第 3 輪：更正被擋下時，舊流程什麼都沒留下）：

| idd-edit 結束碼 | 意思 | 本 skill 接著做 |
|---|---|---|
| 0 | 已就地更正 | 回報「已更正」與 backup id，不貼任何 comment |
| 9 | 使用者在預覽時拒絕，或預覽後沒有寫入（沒有完成 apply，也沒有 discard） | 照 idd-edit 的 report 回報（拒絕或沒有寫入），不貼、不改 |
| 7 | 已寫入，但讀回失敗或內容不符 | 回報「已寫入但無法確認，請手動檢查該 comment」，**不貼 errata**（更正其實已經寫進去，貼「未成功」會留下一句錯的話） |
| 4 | 更正被拒絕，或寫入失敗 | **改貼 errata**：照下方「其他作者」的路徑，以 `--correction-file` 的內容摘要寫成 errata 說明貼出，並在說明中註明「就地更正未成功：<idd-edit 的拒絕原因>」——錯的原文至少有一則指向正確內容的更正。**例外**：idd-edit 的 report 寫 `REFUSED(egress)` 時不摘要更正內容（那是 egress 擋下的文字，轉述等於繞過它），只說明「更正被 egress 擋下」並請使用者處理（#351 verify 第 7 輪）。report 寫 `REFUSED(unattended)` 時（雲端 session 沒有人在場，而這個更正要先問，#958）不貼，只回報：errata 一樣要先問 |
| 2、3、5（或其他非 0） | 參數有誤，或 `--correction-file` 讀不到、被路徑閘門擋下 | **不貼、也不讀那個檔案**：回報參數錯誤，請使用者修正後重跑。被 #155 路徑閘門擋下的檔案，不能改由 Read 讀出、摘要後公開（#351 verify 第 6 輪） |

**其他作者 → 只 post errata comment**：不呼叫 idd-edit、target comment 不動，也不提示 `--override-user-content`（協作者的 comment 屬 verbatim-preserve，`--correct` 沒有 override）。`--body` 是 errata 說明；這條路徑不讀 `--correction-file`（它只給你自己的 comment 用，路徑檢查在 idd-edit 裡）。若那則 comment 是你用另一個 GitHub 帳號寫的，切到那個帳號（`gh auth switch`）再跑一次，就會走就地更正：

```markdown
## ⚠️ Errata

This notice concerns [comment {target-comment}](https://github.com/{repo}/issues/{issue}#issuecomment-{target-comment}).

### 錯在哪與正確內容
{body}

<!-- idd:comment type=errata date=YYYY-MM-DD target-comment={target-comment} -->
```

**就地更正沒成功、改貼 errata 之後，在原 comment 頂端留指標**（#351 verify 第 5、6 輪）：errata 是另一則 comment，直接讀原 comment 的人或 AI session 看不到它。只有上表 exit 4 那一列（你自己的 comment）才做。提示不會遮住原 comment 的標題：原 comment 以 IDD 的標題或標記開頭時，idd-edit 把它放在那幾行底下（#365）。接著跑：

```
IDD_CALLER=idd-comment-errata \
  /idd-edit comment:{target-comment} --repo {GITHUB_REPO} --prepend-note --reason "此 comment 有誤，更正見 {errata comment URL}"
```

這一步走 idd-edit 自己的預覽與確認；使用者拒絕或被擋下時只回報，不影響已貼出的 errata。其他作者（含 OWNER 與 bot）的 comment 不加：那是第三方原話（2026-10-17 使用者決定），也不提示 `--override-user-content`。

#### Template: `reply`（v2.100.0+，#269 — human-facing 逐點回覆）

```markdown
## 🧑‍🏫 Reply

> **Point {i}**（{points 來源標示，如 review 日期}）：
> 「{對方原文，逐字}」

{該點的處理說明：改了哪裡（file / section / theorem / symbol）、怎麼改、cross-link commit / PR / label}

**狀態**：✅ 已解決（`{merge SHA / PR}`）｜⏳ open / pending（{原因與下一步}）

（…每點重複以上三段，依對方原始順序…）

---

**整體狀態**：{merged SHA、同步狀態（如 Overleaf / deploy）、下一步}

<!-- idd:comment type=reply date=YYYY-MM-DD points-from={comment-url|issue-body|user-pasted} calibrated={yes|no} -->
```

#### Reply drafting pipeline（reply 專屬，強制順序）

reply 是**寫給人看的 correspondence**，不是 audit log。draft 依以下順序執行，順序本身是契約：

**R1 — Points-source 解析（`--points-from`，三層鏈）**：flag 必填（Step 2 validation 擋缺席）。值域：comment URL（逐點取自該 comment 的 blockquote / 列點）或字面值 `issue-body`。`issue-body`（或 URL 解析不到列點）→ 預設抓 issue body 的 Original text blockquote（idd-issue 建案紀律寫入的逐字原文）→ 仍解析不到 → 要求使用者貼上原文，**不得**自行歸納。逐點內容一律 verbatim blockquote，**禁止 paraphrase 對方原文**——收件人看到自己的話被改寫即失去信任（IC_R007 同源紀律）。**但 verbatim 服從 privacy-scrub gate**：reply 是唯一逐字重製第三方原文的型別，當某點引文含私人／PII 內容（尤其 layer 3 使用者貼上的外部原文），**scrub 優先於 verbatim（衝突時 redaction 勝）**——egress 的 `--scrub-attested` 本就掃整個 body 含 blockquote，此處明文化該優先序，避免執行者過度字面化 verbatim 而把未遮蔽的第三方 PII 推上 remote。**Layer-3 tier floor（#272，normative — 見 rules/privacy-scrubbing.md § Reply layer-3 payload tier floor）**：SCRUB_LEVEL 是 repo-visibility-keyed（third-party=enforce / own-public=warn / own-private=light），reply 的典型情境（第三方逐字內容貼到使用者自己的 repo）落在 warn / light、永不 enforce——但 layer 1/2 的內容本已在本 repo remote（零新增暴露），**唯一的新增暴露通道是 layer 3（使用者貼上的外部原文）**。故 tier floor 只綁 layer 3：

- **LIGHT 不適用於 `points-from=user-pasted` 的 reply**（不論 repo visibility）。最低 **WARN ＋ AskUserQuestion 顯式確認**「此段第三方逐字內容確認可進 remote？」（附 redact 選項）。**Floor 是下限不是替代**：確認通過後以 `max(repo-derived tier, warn)` 派送——repo tier 為 light → 升 `warn`；為 warn → 維持 `warn`；為 **enforce（third-party repo）→ 維持 enforce**，block-with-diff 流程照常跑，**不得**因確認而降級。
- **Unattended context 下不 post**：layer-3 reply 在 unattended（`is_unattended` / UNATTENDED MODE directive）一律 refuse ＋ 印說明（tier floor 需要人的確認），留待 attended session。
- Marker 必記 `points-from=user-pasted`，讓 gh-egress 的機械 backstop（net item 4：雙 marker token ＋ attested=light → exit 13 refuse）可 deterministic 兜底。marker 是 belt-and-suspenders，本手續才是主 gate。
- Layer 1/2（comment URL / issue-body）維持 repo-tier 預設，不受 floor 影響（比例原則）——**前提是 layer-1 的 comment URL 屬於 destination repo**（「內容已在同 repo remote、零新增暴露」的豁免理由才成立）。**跨 repo 的 comment URL 是 external source**：解析時視同 layer 3（marker 記 `points-from=user-pasted`、套用本 floor）——把別的（尤其 private / 第三方）repo 的內容逐字帶進本 repo 是一次新的跨受眾揭露。

**R2 — verify-before-claim gate（per-point，非 issue-level）**：每一點在 draft 宣稱「已解決」之前，先驗證證據存在。**證據是 per-point 的，不是 per-issue**：`git log -E --grep`（pattern 來自 `scripts/issue-ref.py --repo <OWNER/REPO> N`，#993）只是**入口**——找到的 commit / merged PR **必須實際包含處理『該點』的改動**（讀 diff 確認觸及該點所指的 file / function / theorem / behavior），才算該點的證據。**嚴禁**「找到任一提及 `#N` 的 commit 就把所有點都標已解決」——那正是本 gate 要防的 over-claim（本 type 的 raison d'être：每句『已修正』都指到真實 diff）。某點找不到對應該點的具體改動 → 該點寫 open / pending，不得宣稱完成。與 idd-close Step 1.6 semantic gate 同族；prose 紀律，不另立 helper script。

**R3 — referent 錨定**：verbatim 引文組裝 + R2 通過 + SHA / file / theorem 引用固定。錨定完成後才進 calibration。

**R4 — perspective-writer soft integration（graceful degrade）**：probe 指令 `check-plugin-presence.sh perspective-writer perspective-writer`（座標 = marketplace name + plugin name，standalone repo `PsychQuant/perspective-writer`）。

**版本地板 `MIN_PW_CONTRACT=4.13.0`**，比較必須 **semver-aware**（`sort -V` 式），**絕不可字面比較**——`2.11.0` 在字串序裡排在 `2.9.2` 之前。4.13.0 是 calibrate 的 header 會帶 `disclosures=` 的地板（#476）：低於這個版本，header 沒有這個屬性代表「太舊、說不出來」，不是「沒有東西要揭露」。先前的地板 4.2.0（consumer 可以不傳 `recipient-rules`、由 skill 自行解析）已包含在內。

```bash
MIN_PW_CONTRACT=4.13.0
# IDD_PLUGIN_DIRS 宣告的目錄先看，再看 cache 裡最新的版本（#824）；status 是 ok、absent、too-old、version-unknown 之一
PW_FOUND=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/plugin-dirs.py" locate --plugin perspective-writer --marketplace perspective-writer --min "$MIN_PW_CONTRACT" | jq -r .status)

if ! "${CLAUDE_PLUGIN_ROOT}/scripts/check-plugin-presence.sh" perspective-writer perspective-writer 2>/dev/null; then
  CALIBRATED=no; PW_REASON=absent
elif [ "$PW_FOUND" != ok ]; then
  CALIBRATED=no; PW_REASON=${PW_FOUND:-version-unknown}
else
  # 命中且版本足夠 → Skill(skill="perspective-writer:perspective-writer")
  #
  # 轉交只有 recipient（resolved --mention login 或人名）。
  # **不要拼任何規則路徑。** 規則位置由上游的 resolve 決定 —— 它會走完整的
  # 三來源順序（subject 目錄 / skill-packaged / legacy 單檔）並跟隨 redirect
  # placeholder。本 repo 複述那套順序 = 在第二個地方養一份會漂移的副本，
  # 而跨 repo 的漂移沒有任何檢查抓得到。契約：perspective-writer README
  # 的 EXTERNAL-CONSUMER CONTRACT 第 2 點。
  #
  # 回傳第一行是 status header：
  #   <!-- pw:calibrate v1 status=person  -->  已套用對象規則
  #   <!-- pw:calibrate v1 status=generic -->  未套用（保守通用語氣）
  # 4.13.0 起可以多帶一個屬性（#476）：
  #   <!-- pw:calibrate v1 status=person disclosures=include-unresolved -->
  CALIBRATED=yes
fi
```

**讀回 status header 並揭露（契約 SHALL，自 perspective-writer 3.1.0；`disclosures=` 自 4.13.0，#476）**：

把 calibrate 回傳的**第一行**放進 `PW_HEADER`，跑下面這段取出兩個屬性，照它印出的那一行查表：

```bash
# PW_HEADER_PARSE_BEGIN
# 屬性以空白分隔。只讀 status= 與 disclosures=；讀不懂的其他屬性一律忽略（上游契約 promise 7）。
PW_ATTRS=$(printf '%s\n' "${PW_HEADER:-}" | sed -n 's/^<!-- pw:calibrate v1 \(.*\) -->[[:space:]]*$/\1/p' | tr -s ' \t' '\n\n')
PW_STATUS=$(printf '%s\n' "$PW_ATTRS" | sed -n 's/^status=//p' | head -1)
# disclosures= 的值是逗號分隔、不含空白的種類，封閉集合四個；沒有揭露時屬性不存在。
# 集合以外的值不照印（header 是模型寫的文字），記成 other。
# The case labels carry their opening parenthesis: without it bash 3.2 ends the $(…) at the first label.
PW_DISCLOSURES=$(printf '%s\n' "$PW_ATTRS" | sed -n 's/^disclosures=//p' | head -1 | tr ',' '\n' | while IFS= read -r k; do
  case "$k" in
    (include-unresolved|include-nested|import-stale|redirect-unresolved) printf '%s\n' "$k" ;;
    ('') ;;
    (*) printf 'other\n' ;;
  esac
done | sort -u | paste -sd, -)
echo "→ calibrate header: status=${PW_STATUS:-unread} disclosures=${PW_DISCLOSURES:-none}"   # 一定要印：模型只看得到 Bash 輸出
# PW_HEADER_PARSE_END
```

第一行不是 header 時兩個值都是空的，印出 `status=unread disclosures=none`；這個情況原本就不在下表，#476 沒有替它定新規則。

| 情況 | 對使用者說什麼 |
|---|---|
| `status=person` | 不必說（`disclosures=` 有值時照下面那一列）。 |
| `status=generic` | **必須說**「本次未套用對象規則，回覆以通用語氣校準」。 |
| `disclosures=` 有值（不論 status，#476） | **必須說**「部分對象規則沒有照原樣套用（`<種類>`，照印出的那一行列出）。直接跑 perspective-writer 可以看到是哪個檔。」`status=generic` 時兩句都說。種類是 `include-unresolved`、`include-nested`、`import-stale`、`redirect-unresolved`；印出 `other` 時說「另有讀不懂的種類」。 |
| `PW_REASON=absent` | 印安裝指令（下方），照常 post。 |
| `PW_REASON=too-old` | 印升級指令，照常 post — **不拒絕**。 |
| `PW_REASON=version-unknown` | 說明 perspective-writer 是從 `IDD_PLUGIN_DIRS` 宣告的目錄載入、它的 `plugin.json` 沒有版本，無法確認夠不夠新，所以沒有 calibrate；照常 post。 |

```
ℹ perspective-writer 未安裝 / 版本低於 4.13.0 — reply 以未 calibrate 的 draft 照常 post（結構完整可用）。
  要啟用 voice / recipient calibration：
    claude plugin marketplace add PsychQuant/perspective-writer
    claude plugin install perspective-writer@perspective-writer
```

**為什麼揭露是必須的**：`status=generic` 的草稿**讀起來完全正常**，與已校準的無法用檢視分辨。它是唯一的訊號；不消費它等於這個失敗模式不存在。上游 3.1.0 已把「讀 header」與「揭露降級」都升為 SHALL。

**`disclosures=` 的揭露為什麼也是必須的（#476）**：少了一部分規則的回覆讀起來一樣正常，理由與 `status=generic` 相同。措辭保持中性，只列種類：header 只放種類、不放檔名（header 會留在貼出的 comment 原始碼裡，檔名可能是本機路徑），所以要知道是哪個檔，得直接跑 perspective-writer。上游無法保證模型一定寫出這個屬性，所以沒有 `disclosures=` 只能當成「沒有被告知」，不是保證。

**誠實邊界**：`status=generic` **無法區分**「該對象本來就沒有規則」（首次通信，正常）與「有規則但沒拿到」（真問題）——上游回傳同一個值，這是其 #6 明列的 known residual。因此揭露文字只能寫成中性的「未套用對象規則」，**不要**寫成暗示出錯的措辭。

**版本不足時 degrade 而非拒絕**：soft integration 的既有姿態是「缺席也能用」，版本不合應比照。拒絕呼叫會讓沒升級的使用者連 reply 都發不出來，而現況只是少了校準——把 soft 變 hard 的代價遠大於收益。

**不新增 install-time `dependencies` 條目**——soft integration 是 runtime-only presence check。與 superpowers 的 hard-dependency 刻意相反：那是 canonical process 替代（無物可退、fail-fast）；calibration 是 enhancement，缺席時 reply 的結構正確性由 R1–R3 自有紀律保證。

**R5 — 不變量**：calibration 不得改動錨定事實——commit SHA、file / theorem 引用、對方原文的 verbatim 引文。違反即 bug。calibration 之後才走 Step 3.5 verify mentions → Step 4 egress（同六型的 gh-egress choke-point，`--scrub-attested` + 有 mention 時 `--mention-attested`）。

### Step 3.5: Verify mentions (v2.32.0+)

Post 前最後一道防線，與送出寫在 Step 4 的**同一個區塊**（#414）：每次 Bash 呼叫都是新的 shell，分開的區塊讀不到前一個建的暫存目錄。

先用 Write 把留言定稿寫進 `mktemp -d` 建的目錄裡的一個檔案。區塊開頭四個值由你填入，保留單引號，值裡的單引號寫成 `'\''`：`<N>` issue 號、`<OWNER/REPO>`、`<SCRUB>`（`enforce`、`warn` 或 `light`）、`<FILE>` 那個檔案的絕對路徑。沒填或填錯，區塊在送出前停下。

### Step 4: Post comment

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'; SCRUB_LEVEL='<SCRUB>'; BODY_FILE='<FILE>'
# 雲端 session（#778）：exit 16（隱私比對命中）或 17（這個 session 的文字要先給人看）時還沒有貼出，gh-egress.sh 會印出這份文字的摘要值。
# 把整個檔的內容給人看；他同意之後，把**印出的那個值照字面**填進下一行、用同一個檔再跑一次。文字變了就要重新給人看：不要自己算。
COMMENT_SHOWN=''
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" scrub="$SCRUB_LEVEL" file="$BODY_FILE" || exit 1
OWNER=${GITHUB_REPO%%/*}; REPO=${GITHUB_REPO#*/}
# Same scratch dir as `rules/tagging-collaborators.md`, and created the same
# fail-closed way. This skill used to keep its own PID-suffixed copy of the
# collaborators file directly under the temp directory; the rule moved to a
# mktemp dir and this copy did not, so the protocol's largest consumer had
# silently diverged from the protocol.
# (The old literals are described rather than quoted: the #288 scan reads these
#  files, and writing a banned path into the explanation of why it is banned is
#  the first thing that check trips on. Third time in this repo.)
TAG_DIR=$(mktemp -d "${TMPDIR:-/tmp}/idd-tagging-XXXXXX") || {
  echo "✗ cannot create a scratch dir for tagging — refusing to continue" >&2; exit 1; }
# EXIT cleans up; each SIGNAL cleans up, restores the default disposition, and
# re-raises itself. The one-liner `trap '...' EXIT HUP INT TERM` looked tidier
# and did something else: on HUP/TERM it ran the cleanup AND replaced the
# default termination semantics, so a caller without `set -e` carried on into
# the verification loop below with the directory already deleted — grep found
# nothing, the loop ran zero times, and the mention gate passed silently. Third
# route into the same silent pass (missing file, missing value, now a swallowed
# signal); this one dies the way the sender asked.
idd_tag_cleanup() { rm -rf "$TAG_DIR"; }
idd_tag_on_signal() { sig="${1}"; idd_tag_cleanup; trap - "$sig"; kill -s "$sig" $$; }
trap idd_tag_cleanup EXIT
for sig in HUP INT TERM; do
  # shellcheck disable=SC2064  — $sig must expand NOW, one handler per signal
  trap "idd_tag_on_signal $sig" "$sig"
done
# 這個 gate 讀的檔案必須先**存在**且**是真的 body**。
#
# 它原本讀一個 PID 後綴的暫存檔（檔名不在此逐字重寫 —— #288 的掃描會讀這個檔案，
# 而把被禁的路徑寫進「為什麼禁它」的說明裡，正是那個檢查第一個踩到的東西）。
# 全 plugin 只有兩處提到那個名字：這裡讀、下面刪。**沒有任何一步寫它。**
# 真正的 body 寫在 Step 4，用的是**另一個**檔名，而且在這個 gate **之後**。
# 所以 grep 讀一個不存在的檔 → MENTIONS 空 → 迴圈跑零次 → 這道自稱
# 「Post 前最後一道防線」的 gate
# **永遠靜默通過**。與 `rules/tagging-collaborators.md` 同一輪修掉的是同一個缺陷，
# 只是這一份沒有人往外看一格。
# 原檔照位元組複製，複製失敗或不完整就停（PR #854）：寫一半的檔不驗證、不送出；`$(cat …)` 會吃掉結尾換行。
cp "$BODY_FILE" "$TAG_DIR/comment-body.md" && cmp -s "$BODY_FILE" "$TAG_DIR/comment-body.md" || {
  echo "✗ the comment file could not be copied whole into the scratch directory — refusing" >&2; exit 1; }
[ -s "$TAG_DIR/comment-body.md" ] || {
  echo "✗ staged comment body is empty — refusing" >&2; exit 1; }

# 抓 body 中所有 @xxx token
MENTIONS=$(grep -oE '@[A-Za-z0-9-]+' "$TAG_DIR/comment-body.md" | sort -u)

# 有 mention 才抓清單：沒有要驗證的就不呼叫 API（沒有 push 權限的 repo 讀不到這個端點）。
if [ -n "$MENTIONS" ]; then
  # `[...]` and `--paginate` both matter: the loop below runs `.[] | select(.login == …)` on this file.
  # Without the brackets `--jq` emits a stream of objects and every mention is refused (jq rc=5);
  # without `--paginate`, collaborator 31 onward is refused as unverified.
  # Every page or none (PR #854): a read that fails after some pages leaves a list that looks valid and is not whole.
  # #958: a cloud session cannot read the collaborators; the people an issue can be assigned to are its list.
  MENTION_LIST=collaborators
  . "${CLAUDE_PLUGIN_ROOT}/scripts/lib/cloud-session.sh" && idd_is_cloud_session && MENTION_LIST=assignees
  gh api repos/$OWNER/$REPO/$MENTION_LIST --paginate --jq '[.[] | {login, name}]' > "$TAG_DIR/collaborator-pages.json" || {
    echo "✗ the collaborator list could not be read in full — a mention cannot be verified; refusing to post" >&2; exit 1; }
  jq -s 'add // []' "$TAG_DIR/collaborator-pages.json" > "$TAG_DIR/collaborators.json" || {
    echo "✗ the collaborator list could not be read — refusing to post" >&2; exit 1; }
fi

for handle in $(printf '%s' "$MENTIONS"); do
  login=${handle#@}
  if ! jq -e ".[] | select(.login == \"$login\")" "$TAG_DIR/collaborators.json" > /dev/null 2>&1; then
    echo "ERROR: $handle not in collaborator list. Aborting post."
    echo "若這真是 collaborator 但 API 沒列到（outside collaborator / 私人 repo），用 --mention-prompt 強制選單。"
    exit 1
  fi
done

# 通過的 login 就是 attestation。`MENTION_ATTESTED` 在本 skill 從未被賦值，而
# 下面的 `${MENTION_ATTESTED:+--mention-attested=...}` 因此永遠省略該 flag ——
# 於是 gh-egress 的 mention net（#117）會把**任何**合法 @mention 一律 refuse
# (exit 11)。documented flow 兩端同時斷：這裡的 gate 開不了火，那裡的網無條件擋。
# idd-issue/SKILL.md:545 早就寫明了這個賦值慣例；本 skill 只是沒有照做。
MENTION_ATTESTED=$(printf '%s' "$MENTIONS" | sed 's/^@//' | paste -sd, -)

# 用 --body-file 避免 backtick / 多行 escape 問題
# 同一份已經過 gate 檢查的檔案，不另外再寫一次 —— 兩個檔名是這個 gate
# 之所以能被繞過的原因。
COMMENT_FILE="$TAG_DIR/comment-body.md"
# （#226）egress 經 gh-egress.sh 派送：$SCRUB_LEVEL 依 rules/privacy-scrubbing.md 解析
# （third-party=enforce / own-public=warn / private=light），派送前先跑 LLM 隱私自審；
# 有 @mention 時另帶 --mention-attested（rules/tagging-collaborators.md 5-step 後）。
# （#272）reply 且 points-from=user-pasted 時，SCRUB_LEVEL 先取 floor：
#   [ "$SCRUB_LEVEL" = light ] && SCRUB_LEVEL=warn   # max(repo tier, warn)；enforce 維持 enforce
# —— SKILL 端是主 gate（wrapper net item 4 只是 light 的機械兜底）。
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" comment "$NUMBER" --repo "$GITHUB_REPO" --body-file "$COMMENT_FILE" \
  --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"} ${COMMENT_SHOWN:+--shown="$COMMENT_SHOWN"}
# 清理由上面的 trap 負責：這次呼叫結束時刪掉 TAG_DIR。
```

### Step 5: Report

```
✓ Comment posted to #NNN (type: {type})
  URL: {comment URL}
```

errata 的就地更正路徑沒有新 comment → 改報 idd-edit 的結果（已更正 / 使用者拒絕 / refuse）。

### Step 6: Auto-Update Issue Body（強制，不可省略）

```
Skill(skill="issue-driven-dev:idd-update", args="#NNN")
```

由本 skill 自己呼叫，不要叫使用者去跑（#457）。

**為何強制**：`idd-comment` post 的 decision / correction / question 會改變 issue 的 Current Status；不同步 body 會導致 `gh issue view` 與 `idd-list` 看到舊 phase。歷史上 idd-close 2.18.0 同樣把 Report + Auto-update 合在一個 Step，造成大量漏跑（見 idd-close 2.18.1 fix）。

### Step 7: Spectra Bridge Resume Prompt（v2.32.0+，僅當 SPECTRA_BRIDGE_ACTIVE=1）

依 [`rules/spectra-bridge.md`](../../rules/spectra-bridge.md) 執行：先確認有主題（7.0），有才寫 bookmark（7.1）、印 resume prompt（7.2）。

#### 7.0 沒有主題就不寫、不印（#524）

```bash
# >>> spectra-topic-gate
# bridge 啟動了，但主題是空的（或只有空白）：bookmark 的 spectra_topic 會是空的，resume prompt 會是
# 「/spectra-discuss 接續  的討論」，沒有主題可接。這時兩樣都不做，只印一行提示。
SPECTRA_RESUME=0
if [ "$SPECTRA_BRIDGE_ACTIVE" = "1" ]; then
  if [ -n "${SPECTRA_TOPIC//[[:space:]]/}" ]; then
    SPECTRA_RESUME=1
  else
    echo "ℹ Detected spectra context, but no topic is known: no bookmark written, no resume prompt printed. To keep the discussion context, run again with --resume-spectra=\"<主題>\"."
  fi
fi
# <<< spectra-topic-gate
```

`SPECTRA_RESUME=0` 時跳過 7.1 與 7.2。不要自己替使用者補一個主題：主題必須是使用者的原話（鐵律第三條）。

#### 7.1 寫 bookmark 檔（僅當 SPECTRA_RESUME=1）

```bash
# >>> spectra-bookmark
if [ "$SPECTRA_RESUME" = "1" ]; then
mkdir -p .claude/.idd/state
cat > .claude/.idd/state/bridge.json <<EOF
{
  "version": 1,
  "created_at": "$(date -u +%Y-%m-%dT%H:%M:%S%z)",
  "spectra_topic": "$SPECTRA_TOPIC",
  "issue_number": $NUMBER,
  "issue_url": "https://github.com/$GITHUB_REPO/issues/$NUMBER",
  "idd_action": "idd-comment",
  "idd_action_url": "$COMMENT_URL",
  "open_questions": $OPEN_QUESTIONS_JSON,
  "next_step_hint": "/spectra-discuss 接續 #$NUMBER 的討論..."
}
EOF
if [ "${CLAUDE_CODE_REMOTE:-}" = true ]; then   # #958
  echo "ℹ Cloud session: this bookmark goes away with the container. Keep the resume prompt below."
fi
fi
# <<< spectra-bookmark
```

若已存在，merge 而非覆寫（保留更早的 `open_questions`，更新 `idd_action` 為最新）。

#### 7.2 輸出 Resume Prompt 區塊（僅當 SPECTRA_RESUME=1）

```
↩ Resume spectra-discuss
═══════════════════════════════════════════════════════════
Paste the following prompt back into the spectra-discuss session
to continue with full context preserved:

  /spectra-discuss 接續 ${SPECTRA_TOPIC} 的討論。
  上輪結論已 comment 到 issue #${NUMBER}（${COMMENT_URL}）。
  ${MENTIONS_LINE}
  待解問題:
  ${OPEN_QUESTIONS_BULLETS}

State saved to: .claude/.idd/state/bridge.json
═══════════════════════════════════════════════════════════
```

**鐵律**：
- **Never auto-invoke `/spectra-discuss`** — 使用者控 pacing
- Bookmark 寫失敗 → 印 warning 但 resume prompt 還是要輸出（prompt 才是真正的 recovery）
- Topic 必須 verbatim，不要 paraphrase
- 沒有主題（`SPECTRA_RESUME=0`）→ 不寫 bookmark、不印 resume prompt，只有 7.0 的那一行提示（#524）

## Metadata Marker 格式

HTML comment 在 GitHub 不渲染，但可 parse：

```html
<!-- idd:comment type=<type> date=<date> [extra=<value>]* -->
```

未來可用 `gh api ... --jq` grep marker 做 comment type filtering（例如 "列出這個 issue 所有 decisions"）。

## 使用範例

### Decision

```
/idd-comment #16 --type=decision \
  --quote="A + D 組合（原始順序 + Intro transparency paragraph）" \
  --body="採方向 A+D，Primary + Boundary thesis 替代 Dual Mechanism。

方向 B 有 HARKing 風險；方向 A 尊重真實研究歷程。"
```

### Note (advisor feedback)

```
/idd-comment #15 --type=note \
  --source="Advisor meeting 2026-04-15" \
  --body="老師同意採用 Primary + Boundary framing，但希望保留 Dual Mechanism 名稱作為 abstract 層級的簡稱。"
```

### Errata（依作者分流）

```
/idd-comment #351 --type=errata --target-comment=5805214375 \
  --section="### Strategy" --correction-file=fixed.md
```

→ 你自己寫的 comment：不 post，委派 `/idd-edit comment:5805214375 --correct --section "### Strategy" --body-file fixed.md`，經它的預覽後就地取代。

```
/idd-comment #17 --type=errata --target-comment=4241327867 \
  --body="原 comment 聲稱 'Holm 校正後 p=.049 顯著'，實際 Holm 未正確校正。真正校正後 p=.146 n.s."
```

→ 協作者寫的 comment：只 post errata comment，原 comment 不動。

### Note with mention (v2.32.0+)

```
/idd-comment #96 --type=note \
  --source="spectra-discuss session 2026-04-28" \
  --mention=Hardy1Yang \
  --body="..."
```

→ 觸發 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md)：抓 `gh api repos/PsychQuant/contact-book/collaborators` → 找到 `@Hardy1Yang` → 插入 body → verify pass → post。

### Reply（human-facing 逐點回覆，v2.100.0+）

```
/idd-comment #141 --type=reply \
  --points-from=issue-body \
  --mention=<reviewer-login> \
  --body="per-point 處理說明素材：各點改在哪個 lemma / section、merge SHA"
```

→ 逐點 verbatim blockquote 對方 review 原文 → 各點處理說明 + SHA 錨定（無證據的點誠實標 open）→ perspective-writer 存在則 calibrate 後 post、缺席則印安裝指令照 post。

### Spectra-bridge resume (v2.32.0+)

```
/idd-comment #96 --type=note \
  --source="spectra-discuss session 2026-04-28" \
  --resume-spectra="ContactBook 雲端資料層 — CloudKit vs Supabase" \
  --mention=Hardy1Yang \
  --body="..."
```

→ Step 0.7 detect 命中 → Step 7 寫 `.claude/.idd/state/bridge.json` + 印 `↩ Resume spectra-discuss` 區塊讓使用者貼回 spectra session。

## 鐵律

- **第一段必 prose**：`decision` / `note` / `correction` 三個長 body 的 types，body 必須以**至少一段完整論述段落（3+ 句）**開頭，解釋 context 與推論鏈條。之後才能接 tables / bullets 作 supporting evidence。**避免通篇 bullet-only**——bullets 容易把邏輯 gap 隱藏在排版底下，三個月後回讀無法重建脈絡。
- **原文必 blockquote**：`decision` type 的 `--quote` 必用 `>` 包住
- **Timestamp 必加**：所有 types 的 metadata marker 含 date
- **errata 依作者分流**：你自己（目前登入的 gh 使用者）的 comment 委派 `/idd-edit --correct` 就地更正、不另貼；其他人（含 OWNER 與 bot）的，以及 verify 報告（不論誰貼的，#538），只貼 errata、不改原文。就地更正沒成功而改貼 errata 時，才提議在你自己的原 comment 頂端加指標
- **外部來源帶來的檔案要保留**（#415，Step 2.7）：留不下來時寫出檔案與原因，不只寫「只在 X 裡」。
- **不走 phase detection**：idd-comment 是 ad-hoc，不觸發 phase 推斷（那是 idd-update 的事）
- **Comment body 要自我解釋**：三個月後回來看，光看 comment 就知道 context。這是「第一段 prose」的動機。
- **任何 @xxx 必走 collaborator API**（v2.32.0+）：禁止從訓練記憶 / 聊天歷史 / git log 推測 handle。違反 = 通知錯人，不可逆。詳見 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md)。
- **reply 是 closing summary 的加項**（v2.100.0+）：不取代 closing summary / verify report / 任何 audit-facing 產出；close gate 不接受 reply 作為 closing summary 替代。
- **reply 的錨定先於 calibration**（v2.100.0+）：R1–R3 錨定完成後才進 R4 calibration；calibration 不得改動錨定事實（見 Reply drafting pipeline R5）。
- **Spectra context 不可靜默忽略**（v2.32.0+）：Step 0.7 判定 `SPECTRA_BRIDGE_ACTIVE=1` 時必須印 resume prompt。使用者要不要回去 spectra 是他的事，但 skill 不能讓 context 默默掉地。這個判定只看 Step 0.7 的三個訊號，不從對話推斷（#525）。例外：主題是空的（`SPECTRA_TOPIC` 沒有值）時不印 resume prompt、不寫 bookmark，只印一行提示使用者帶 `--resume-spectra` 重跑（#524，`rules/spectra-bridge.md`）。

## 與其他 idd-* skill 的關係

| Skill | comment 類型 | 何時用 |
|-------|------|------|
| `idd-issue` | Problem / Type / Expected | 建立 issue |
| `idd-diagnose` | Diagnosis report | 分析 root cause |
| `idd-implement` | Implementation Plan / Complete | 實作前/後 |
| `idd-verify` | Verify findings | 驗證結果 |
| `idd-close` | Closing Summary | 結案 |
| **`idd-comment`** | **Ad-hoc 決定 / 外部 context / 未決問題** | **流程外的重要記錄** |
| `idd-update` | Body Current Status | 其他 skill 結尾自動呼叫 |
| `idd-edit` | 編輯既有 comment | 修 typo / 補說明 / 標記過時 |

## Next Step

一般情境：comment 後繼續當前 phase（diagnose / implement / verify）。

Errata 情境：就地更正路徑的更正已由 idd-edit 完成；協作者的 comment 不改，errata comment 就是更正紀錄。
