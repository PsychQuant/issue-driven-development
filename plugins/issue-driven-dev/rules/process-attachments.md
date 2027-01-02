# Rule: Process Attachments

> Issue body / comments 含 attachment(docx / pdf / image / 其他 binary)時,**忽略附件 = 忽略來源**。所有 idd-* skills 在讀 issue 時都必須處理附件 — 上游負責下載,下游負責檢查。

## Why this rule exists

`gh issue view --json body` 抓到的只是 markdown 字面 — link target 的內容**不在** JSON 回應裡。如果 skill 沒主動 fetch + parse,等於只看了 issue 標題式的概述,完整 source-of-truth(摘要 / 老師 feedback / 受試者資料 / 圖表)被忽略。

歷史案例: kiki830621/collaboration_liu-thesis-analysis#21 — `idd-diagnose` 跑時沒讀附件 docx,後續 spectra-propose 重建出來的 design.md / spec.md 漏了「mismatch / SP 作為機制 / construct mapping」三個從附件結尾段落才能讀出的關鍵 narrative bridge。修補成本 = 一輪 design/spec/tasks edit + version bump。

## Single source of truth: helper script

**機械工作(detection / download / manifest write / diff check / disk verify)由 `scripts/process-attachments.sh` 處理**,SKILL.md 直接 call 不再 inline curl/jq。理由:文檔 link Claude 不一定 follow,shell call 一定執行。

```bash
# 上游下載(idd-issue / idd-diagnose)
bash $CLAUDE_PLUGIN_ROOT/scripts/process-attachments.sh download <NUMBER>

# 下游檢查(idd-implement / idd-verify / idd-report)
bash $CLAUDE_PLUGIN_ROOT/scripts/process-attachments.sh check <NUMBER>

# 結案 disk 驗證(idd-close)
bash $CLAUDE_PLUGIN_ROOT/scripts/process-attachments.sh verify <NUMBER>
```

第四個指令 `register-local` 把檔案留在這台機器、不上傳(#420,見下方〈只存本機的附件〉)。skill 不直接呼叫它:由 `scripts/attach-upload.py` 決定並呼叫。

Repo 由 `scripts/find-idd-config.sh repo` 決定(規則見 [config-protocol](../references/config-protocol.md) mechanism 4、5):這個 repo 自己的設定寫的 `github_repo`,沒有就是它的 `origin`;不讀上層別的 repo 或資料夾的設定(#636、#321、#830)。`origin` 要能讀成主機加恰好兩段路徑,而且主機是 gh 對不帶主機的 `OWNER/REPO` 會問的那一台(`GH_HOST`,沒設就是 `github.com`),否則回 exit 2。可用 `--repo owner/repo` 顯式 override。`IDD_CALLER` 環境變數記錄到 manifest `fetched_by` 欄位。

附件網址認兩台主機:`github.com` 與 issue 所在的主機(`--repo HOST/OWNER/REPO` 的主機,沒有就是 `GH_HOST`);每個請求只帶那一台主機的 token。別的主機上看起來是附件的連結不會抓,逐一印在 stderr(`⚠ … links files that this script does not fetch`):那不是「沒有附件」,要告訴使用者,或用對的 `GH_HOST` 重跑(#831)。

完整 script 內容見 [`scripts/process-attachments.sh`](../scripts/process-attachments.sh)。

## Scope(誰在哪一階段做什麼)

| Skill | Action | 用 script 哪個 command |
|-------|--------|-----------------------|
| `idd-issue` | 來源附帶素材 → 交給 `scripts/attach-upload.py`(私有 repo:上傳 release;公開 repo:先不上傳,問一次,#415;別人帳號底下而且沒有 release 的 repo:不自動建立,#430;沒有寫入權:不碰 release,#430;設定或使用者說不上傳:只存本機,#420。沒上傳的在 issue body 列檔名、大小、SHA-256)+ 下載到 attachment dir | `download` + `attach-upload.py` |
| `idd-diagnose` | Step 1.5 fetch issue 全部 attachment | `download` |
| `idd-all` | Phase 2 沿用既有的 Diagnosis、沒有重新診斷時(#350):檔案不在這個目錄(新的 clone、新的雲端容器)就補抓,抓不到就重新診斷 | `check` + `verify`,回 exit 1 時 `download` |
| `idd-implement` | Step 1.2 確認 manifest;偵測 diagnose 後新增 | `check` |
| `idd-verify` | 把 attachment 路徑塞進 reviewer agent prompt | `check` + 用 `attachments/issue-NNN/` 路徑 |
| `idd-close` | 確認 closing comment 引用的檔案還在 disk,內容也沒有變(SHA-256) | `verify` |
| `idd-report` | 報告引用 attachment 用相對 path | `check` |
| `idd-comment` | issue 上已有的 attachment:引用時用相對 path,不主動 fetch。留言引用的外部訊息帶檔案:照下方〈外部來源帶來的檔案〉保留(#415) | `attach-upload.py`(只在外部訊息帶檔案時) |
| `idd-update` / `idd-edit` | 引用 attachment 時用相對 path,不主動 fetch | (不 call script) |
| `idd-list` / `idd-config` | 不分析 issue 內容 | (不適用) |

下游若發現 manifest 缺漏(`check` 回 exit 1) → **不 auto-fetch**,而是輸出警告引導使用者重跑 `idd-diagnose`。理由:下游補抓會 mask 上游 skill 的 bug,讓「忘了處理 attachment」這類錯誤晚被發現。唯一的例外是上表 `idd-all` 那一列:它代替那一次沒有跑的 `idd-diagnose`,所以由它下載。

## 外部來源帶來的檔案（idd-issue、idd-comment 共用）

上面各節講的是 **issue 上已經有的** attachment。這一節講另一件事：skill 讀的外部來源（Telegram 訊息、信件、文件）自己帶著檔案，而這些檔案還不在 issue 上（#415）。漏掉它們，issue 讀起來完整，之後卻找不到當時討論的那份檔案。

**誰要做**（封閉列舉，只有這兩個，不得依性質相似類推）：

1. `idd-issue` Step 1 讀來源時。
2. `idd-comment` 的每一個 type（`decision`、`note`、`question`、`correction`、`link`、`errata`、`reply`）：只看留言引用的外部訊息有沒有帶檔案，不看 type。

**下載**：用該來源的 adapter（`idd-issue` Step 1 的 Source Type Adapter 表）。下載到 session 暫存目錄（`mktemp -d` 建的絕對路徑），不放進 repo 工作樹：這些常是第三方的原始文件。

Telegram 用 `mcp__plugin_che-telegram-mcp_telegram-all__download_message_media`，一次一則訊息，三個參數都必填：`chat_id`（整數）、`message_id`（整數）、`output_dir`（暫存目錄的絕對路徑）。回傳 `message_id`、`type`、`path`、`size`；往下交的是回傳的 `path`，不是自己猜的檔名。同一個檔案已經在 `output_dir` 裡時不會重新下載。這個工具在工具清單裡只有名稱、沒有參數定義時（deferred），先用 ToolSearch 載入它的定義再呼叫；沒有載入就呼叫會失敗，那不代表工具不存在。

**下載失敗才走手動**：呼叫失敗時（載入後仍沒有這個工具，或呼叫回傳錯誤，例如權限不足、檔案已過期），列出每個檔案是什麼（時間、傳送者、說明文字、推測的檔名），附上工具回傳的失敗原因，請使用者存到指定路徑後再繼續。不可以沒試過就走手動，也不可以靜默略過。

**下載之後**，交給 `scripts/attach-upload.py`（每個檔一組 `--file <path> --desc <ASCII 簡短描述>`；檔名規則沿用 #286，由 script 處理）：

| Skill | 呼叫方式 | 結果 |
|-------|----------|------|
| `idd-issue` Step 4 | `--public-policy skip`，不帶 `--record-file` | 私有 repo：上傳到 attachments release，URL 寫進 issue body。公開 repo（或讀不到是否公開）、沒有寫入權、或在雲端 session：不上傳，script 把同一段清單寫進 issue body |
| `idd-comment` | `--public-policy skip --record-file <暫存檔>` | 私有 repo：上傳到 attachments release，stdout 的 URL 寫進留言。公開 repo（或讀不到是否公開）、沒有寫入權、或在雲端 session：不上傳，`--record-file` 裡是一段清單（檔名、大小、SHA-256）與原因（公開 repo 時是「公開 repo，未上傳」），把那一段原樣放進留言 |
| `idd-implement` Step 5b（實作產出的圖表，不是外部來源，上傳規則相同） | `--public-policy skip --record-file <暫存檔>` | 同 `idd-comment`，寫進 Implementation Complete 的 `### Figures`；互動時照下一節問一次 |
| 每一個 skill，設定 `attachments_mode` 是 `local`，或使用者帶了 `--no-upload` | 同一個呼叫；使用者帶了 `--no-upload` 時 `--no-upload yes` | 不上傳：複製到 `issue-N/`，表格寫進 issue body 或 `--record-file`。照下方〈只存本機的附件〉 |
| 每一個 skill，使用者在這次對話明說要上傳到公開 repo（先前已經說了，或是回答下一節的問題） | `--public-policy upload` | 有寫入權就上傳 |

### 公開 repo：先不上傳，問一次

公開上傳收不回來，所以在公開 repo 上（或讀不到是否公開時）每一個附件都先不上傳，不分來源：第三方的檔案、信件附件、使用者自己貼的截圖都照這一條（維護者 2026-12-19 的決定）。

不知道那個 repo 的附件可不可以上傳時也照這一條（`mode-unknown`，#420）：執行的資料夾（`--cwd`）不是它的 clone，那裡的設定也沒有提到它。它自己的 clone 可能設了 `attachments_mode: local`。有那個 repo 的 clone 就用 `--cwd` 指過去，或在設定的 `candidates` 列出它，就不必問。

- **使用者在這次對話已經明說要上傳**：不再問，直接帶 `--public-policy upload`。只說「附上」「記下來」不算；要說的是上傳到那個 repo。
- **互動時，`idd-issue` 與 `idd-implement`**：先把同一個呼叫加上 `--check` 跑一次（不寫任何東西）。印出 `plan<TAB>ask<TAB>…` 才問，用 AskUserQuestion 把要問的併成一題：哪幾個檔案、哪個 repo、原因（公開之後收不回來；`mode-unknown` 時是不知道那個 repo 有沒有設定不上傳）；選項是「上傳」與「不上傳，只留清單」。一次執行只問一次：一次建立好幾張 issue 時，先對每個目標 repo 跑 `--check`，再合在一起問。答案決定旗標，接著才做那一次真正的呼叫。沒有回答當成不上傳。
- **互動時，`idd-comment`**：不問。照上表不上傳、留清單，並在回報寫明使用者可以要求上傳。
- **無人值守**（`scripts/lib/unattended-state.sh` 的 `is_unattended`，或 UNATTENDED MODE 指示）：不問、不上傳、不停下。清單留在 issue，報告寫明哪些檔案沒有上傳。

### 雲端 session：不上傳（#958）

在 Claude Code 雲端 session（`CLAUDE_CODE_REMOTE=true`）裡，原本要上傳的附件一律不上傳：`gh` 讀 release 走 GraphQL，在那裡被擋，而 403 不等於「沒有這個 release」。`scripts/attach-upload.py` 直接列出清單（檔名、大小、SHA-256），原因寫明是雲端 session；`--public-policy upload` 與 `--create-release yes` 也不會讓它上傳，`--check` 印 `plan<TAB>not-uploaded<TAB>cloud-session`，所以不問。回報寫明檔案沒有留在 issue 上，要留請在本機附上。清單直接寫進 issue body（不帶 `--record-file`）而那份文字被擋下時（#778），script 以 1 結束，stderr 寫出全文留在哪個檔；有印摘要值時，人看過全文並同意後，同一個呼叫加上 `--shown` 與那個值。只存本機的附件照下方〈只存本機的附件〉。

### 別人帳號底下的 repo：不自動建立 release

repo 的 owner 不是執行者的帳號時（組織的 repo 也算），`attachments` release 還不存在就不自動建立：建立 release 會通知那個 repo 的關注者，也收不回來（#430，維護者 2026-12-19 的決定）。由 `scripts/attach-upload.py` 判斷；已經有那個 release 就照常上傳（公開 repo 仍先照上一節）。

- **互動時，`idd-issue` 與 `idd-implement`**：`--check` 的 REASONS 有 `new-release` 就在上一節的同一題裡一起問，寫明會在哪個 repo 建立公開可見的 release。使用者同意才帶 `--create-release yes`。只同意上傳、沒同意建立時不帶。
- **互動時，`idd-comment`**：不問，照上一節留清單並在回報說明。
- **無人值守**：不問、不建立、不停下，留清單。

檔案只在 session 暫存裡：私有 repo 的上傳要在同一個 session 做完。

### 只存本機的附件（#420）

照片、名牌、第三方私訊這類檔案，即使是私有 repo 也可能不該放上 GitHub。這時檔案留在 repo 的工作樹裡，由 git 忽略，issue 只寫 repo 相對路徑與 SHA-256。

**什麼時候**（封閉列舉，只有這兩種）：

1. 設定裡 `attachments_mode` 是 `local`（預設 `release`，見 [config-protocol](../references/config-protocol.md)）。由 `scripts/attach-upload.py` 自己讀，skill 不必傳。
2. 使用者這一次帶了 `--no-upload`：呼叫時帶 `--no-upload yes`，沒帶就是 `--no-upload no`。空的或沒填好的值會停下，不當成「可以上傳」。

設定讀的是 `--cwd` 那個 clone 的，不是 session 所在資料夾的，所以跨 repo 時 skill 要把 clone 的路徑帶到（`/idd-all` 呼叫 `idd-issue` 時帶 `--cwd`）。linked worktree 與 IDD 建的 clone 另外看主資料夾同一個位置的設定：那裡是 `local` 就不上傳；主資料夾沒有那個資料夾、而別的資料夾設了 `local` 時停下。被 git 追蹤的設定檔（別人的 PR 可以帶來）只能更嚴，不能解除上層的 `local`。寫了卻沒有人會讀的設定（鍵拼錯、寫在 `groups` 裡、寫在順位較低的設定檔）也會停下，見 config-protocol。

這時不問公開 repo 與建立 release 那兩題（`--check` 印 `plan<TAB>local<TAB>`），`--public-policy upload` 與 `--create-release yes` 也不會讓檔案上傳。公開 repo 不會自動切成 `local`：沒有設定時照上面兩節。

**script 做的事**：複製到 `.claude/.idd/attachments/issue-N/`，檔名與上傳時的規則相同（`issue_<N>_<描述>.<副檔名>`，撞名就換名）；在 manifest 加一筆本機條目；把下面這個表格寫進 issue body（有 `## Current Status` 時寫在它上方，`idd-update` 會重寫它下面的東西），或寫進 `--record-file` 交給 skill 放進留言（原樣放，不改寫）：

```markdown
### Local attachments（僅存本機的附件）

| File | Path | SHA-256 |
|---|---|---|
| `issue_7_photo.jpg` | `.claude/.idd/attachments/issue-7/issue_7_photo.jpg` | `2ae0236747…（64 個字元）` |
```

`check` 只認這個標題下、照這個寫法、路徑正好是這張 issue 資料夾的列；issue 與留言是別人也能寫的，不合的列只在 stderr 報數量。

**git 忽略**：複製之前先確定 git 會忽略那個檔，寫兩個地方：

- 執行目錄的 `.gitignore`：git 還沒有忽略那個檔時，加下方〈.gitignore guidance〉那兩行（只追蹤 `_manifest.json`）。別的 clone 靠它。
- git 目錄的 `info/exclude`：一律寫同樣的規則。`.gitignore` 是被追蹤的檔案，換到沒有那個 commit 的 branch、或 `git stash` 之後就不在了，那時 `git add -A` 會把檔案收進去；`info/exclude` 不隨 branch 變，linked worktree 也共用。

寫了還是不忽略（後面有規則把它收回來、檔案已被追蹤、路徑經過連結、`.claude` 自己是另一個 git repo、git 目錄不能寫）就停下，什麼都不複製，因為下一次 commit 就等於上傳。以後才加的 `!` 規則、或 `git add -f`，script 擋不了。`.gitignore` 與 manifest 的改動要一起 commit，別台機器才知道有這些檔案。

**限制**，回報時要告訴使用者：

- 只有工作樹裡有這些檔案的機器讀得到（自己同步資料夾也算）；其他人只看得到路徑與 SHA-256。同一台機器的另一個工作樹也沒有：檔案留在登記時的那一個，`check` 與 `verify` 會說主工作目錄有沒有。
- 檔案在 linked worktree 裡時，`git worktree remove` 會不說一聲就刪掉它；`idd-worktree.sh cleanup`（`/idd-close` 會呼叫）看到就留著 worktree，列出檔案（exit 8）。
- 沒有備份。雲端 session（`CLAUDE_CODE_REMOTE=true`）結束後工作樹就不在了，script 會印 `⚠`，要在那之前把檔案另外存。
- manifest 會進 git，條目的來源用的是 `--desc`，所以描述不寫私人內容。

**不複製也不上傳**：沒有寫入權（`.gitignore` 與 manifest 不寫進別人的 repo），或執行目錄不屬於 issue 所在的 repo（資料夾名稱只有 issue 編號，會跟這個 repo 的同號 issue 混在一起）。兩種都照「未上傳」的清單列出，stderr 寫檔案現在在哪裡，要告訴使用者。

**留不下來時要說原因**：下載失敗而使用者也沒有另外存檔時，留言寫出是哪個檔案、為什麼沒有留下（工具回傳的原因）。不要只寫「檔案只在 Telegram 裡」這種看起來像刻意決定的句子。

## Storage location

```
.claude/.idd/attachments/issue-{NNN}/
  ├── 檔名.docx
  ├── 圖片.png
  └── _manifest.json
```

每個 issue 一個子目錄。檔名保留原始 filename(URL 解碼後)。

**Manifest schema**(由 helper script 寫入):

```json
{
  "issue": 21,
  "fetched_at": "2026-04-30T03:13:02Z",
  "fetched_by": "idd-diagnose",
  "files": [
    {
      "filename": "1.docx",
      "url": "https://github.com/user-attachments/files/27209809/1.docx",
      "sha256": "2ae0236747...",
      "size_bytes": 16363
    }
  ]
}
```

下載失敗的條目改為:

```json
{ "filename": "...", "url": "...", "error": "download_failed" }
```

只存本機的條目(#420,沒有 `url`;`source` 是檔案從哪裡來的簡短描述):

```json
{ "storage": "local", "filename": "issue_7_photo.jpg", "sha256": "2ae0236747...", "size_bytes": 16363, "source": "photo" }
```

`download` 重寫 manifest 時保留這些條目,因為重新下載拿不回來;manifest 損毀而裡面有這種條目時,`download` 停下(exit 2),不覆寫。`verify` 對每一個有 `sha256` 的條目比對檔案內容,不同就 exit 1;本機條目的檔案不在這個工作樹裡時,只警告「僅存本機、這個工作目錄沒有」,不擋;主工作目錄有的話會寫出路徑。

`download` 不覆寫工作樹裡已經有的檔案,除非那就是 manifest 記錄的、同一個網址先前下載的內容(比 SHA-256):manifest 可能在另一個 branch 上,而誰都能貼一個結尾同名的網址(#420)。撞名時下載的檔案換名(`<名稱>-<網址雜湊 8 碼>.<副檔名>`)。issue 表格列出的檔名也算有人用。

同一張 issue 的資料夾一次只有一個 script 在寫(對資料夾的 `flock`,行程結束就放開,不留檔案)。等另一個超過 60 秒(`IDD_ATTACHMENTS_LOCK_WAIT` 可改)就 exit 1,什麼都不寫。

檔名被拒絕的條目(不下載、`filename` 為 `null`):

```json
{ "filename": null, "url": "...", "error": "unsafe_filename" }
{ "filename": null, "url": "...", "error": "unsafe_filename", "reason": "reserved_name" }
```

`reason: "reserved_name"` 表示 URL 解出來的檔名是 `.gitignore`、`.gitattributes` 或 `_manifest.json`(不分大小寫)。這三個名字在 `issue-N/` 裡有特殊意義 —— 前兩個 git 會讀、第三個是 manifest 自己的路徑 —— 所以一律不寫入(#449)。

沒有 `reason` 的 `unsafe_filename` 另有一種來源:網址的路徑含 `.`、`..` 或編碼過的斜線(issue 內文是別人能寫的,而下載帶著 token):這種網址完全不請求(#831)。判斷在 `scripts/lib/attachment_links.py`。

`fetched_by` 來自 `IDD_CALLER` 環境變數,skill 應設這個變數作為 audit 標記:

```bash
IDD_CALLER=idd-diagnose bash $CLAUDE_PLUGIN_ROOT/scripts/process-attachments.sh download 21
```

## Parsing(by Claude, not by script)

Script 只下載 + 寫 manifest,**parse 不是 script 的工作**。Skill 在 download 完後用適當工具讀內容:

| 副檔名 | 工具(MCP-first) |
|--------|-----------------|
| `.docx` | `che-word-mcp` MCP tool;fallback `pandoc -f docx -t markdown` |
| `.pdf` | `che-pdf-mcp` MCP tool;fallback `pdftotext` |
| `.png` / `.jpg` / `.jpeg` / `.gif` / `.webp` | `Read` tool(Claude 多模態直讀) |
| `.xlsx` / `.csv` | `excel-to-json` skill / `che-duckdb-mcp` |
| `.txt` / `.md` | `Read` tool |

**MCP / cli 都沒有** → 警告「無 parser,attachment 已下載但未 parse,請手動處理」,但 skill 仍繼續執行(parse 失敗不該 abort 整個 diagnose flow)。

## Reference convention(idd-* comments)

當 idd-* skill 在 GitHub comment 引用 attachment 內容,**必須**用 repo 內相對 path,不要重複 paste 全文:

```markdown
依摘要(`.claude/.idd/attachments/issue-21/1.docx`)結論段「機器人所展現的肢體語言因未完全符合人類的真實感而造成負荷」...
```

**禁止**:
- 直接貼 attachment URL 作來源(URL 可能 expire / private 看不到)
- 只憑記憶引用內容不標 attachment path
- 把 attachment 內容大段 paste 進 comment(comment 應 link 不應重述)

## .gitignore guidance

`.claude/.idd/attachments/` 含 binary,**預設 commit 進 repo**(因為 attachment 是 issue 審計軌跡的一部分)。只存本機的附件例外:script 會先加上下面這兩行才複製(#420)。這兩行也會讓之後下載的附件不進 git。

若 attachment 含敏感資料(受試者個資 / 未發表資料 / 私人文件),使用者可在 `.gitignore` 加:

```
# 不上傳 attachment 內容到遠端,但保留 manifest
.claude/.idd/attachments/*/*
!.claude/.idd/attachments/*/_manifest.json
```

只 ignore 二進位內容,保留 manifest(讓協作者知道有 attachment、URL 是什麼,需要時自行 fetch)。

不要寫成 `.claude/.idd/attachments/**`:`**` 連 `issue-N/` 目錄本身都匹配,git 排除目錄後不再往下看,底下的 `!…/_manifest.json` 撈不回來,manifest 會跟著被忽略(#432)。`*/*` 匹配 `issue-N/` 裡的每一個項目(檔案與子目錄),但不匹配 `issue-N/` 本身,所以 `git add .claude/.idd/attachments/issue-N` 只會加入 manifest。`scripts/tests/attachments-gitignore-example/` 對本段範例逐字驗證。

範圍與前提:

- 只涵蓋 `issue-N/` 底下 —— 那是 IDD 唯一寫入附件的位置(見下方 Iron rules 的 Storage location)。直接放在 `.claude/.idd/attachments/` 的檔案不會被忽略
- 前面的規則若已排除 `.claude/` 或 `.claude/.idd/`,manifest 一樣撈不回來(同一個「被排除的目錄不能從底下 re-include」限制)。IDD 自己的 run-log carve-out(`idd-issue` Stage 4.5 寫的 `.claude/.idd/*` 那一串)也算:在那一串之後、本範例之前加一行 `!.claude/.idd/attachments`
- 已經 commit 的檔案不受影響 —— `.gitignore` 只管還沒被追蹤的檔案。IDD 預設會 commit `issue-N/`,所以先前下載過的附件要先 `git rm -r --cached .claude/.idd/attachments/issue-N` 再 commit;已經 push 出去的內容仍留在歷史裡,要另外清歷史(#449)
- 範例要放在 **repo 根目錄**的 `.gitignore`:pattern 以 `.gitignore` 所在目錄為準,而 `process-attachments.sh` 把附件寫在執行當下目錄(`$PWD`)的 `.claude/.idd/attachments/` 底下。從根目錄跑 IDD skill 時兩者一致;在子目錄(例如 `pkg/`)裡跑,附件會落在 `pkg/.claude/.idd/attachments/…`,根目錄的這兩行涵蓋不到(#449)

## Iron rules

- **下載 = mandatory for upstream**: idd-diagnose / idd-issue 偵測到 attachment URL 必須 call `download`,不可「我覺得不重要就跳過」
- **不上傳就是不上傳**: `attachments_mode: local` 或 `--no-upload` 時,skill 不得用別的方式(`gh release upload`、貼進留言、commit)把檔案送上 GitHub(#420)
- **Reference by path, never by URL**: comment / report 引用 attachment 用 repo 相對 path
- **Failure must be visible**: script `download` 失敗會把 `error` 條目寫進 manifest;skill 必須把警告 surface 給使用者,禁止靜默
- **Downstream never auto-repairs upstream**: 下游 `check` 回 exit 1 → 警告 + 引導回上游,不 silent fallback 到自己 download
- **Storage location is fixed**: `.claude/.idd/attachments/issue-{NNN}/`,skill 不允許各自選位置
- **Script is source of truth**: 機械工作(curl / jq / sha256)由 helper script 處理,SKILL.md 不得 inline 重新實作

## Related rules

- `references/config-protocol.md` — config 的查找規則(`.claude/.idd/local.json` 是新主路徑)
- `rules/spectra-bridge.md` — bridge bookmark 在 `.claude/.idd/state/bridge.json`
- `rules/tagging-collaborators.md` — @mention 驗證(與 attachment processing 並行)
