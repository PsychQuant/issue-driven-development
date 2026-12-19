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

Repo 自動從 walk-up config 解析(支援 `.claude/.idd/local.json` / `.claude/issue-driven-dev.local.json` / `.claude/issue-driven-dev.local.md`);可用 `--repo owner/repo` 顯式 override。在 git repo 裡,walk-up 只讀這個 repo:從工作目錄的實際路徑(符號連結解開後)到 repo 的最上層,三種設定檔都算設定。repo 裡沒有設定寫 `github_repo` 時,由這個 repo 自己的 `origin` remote 推導,不讀上層別的 repo 的設定(#636、#321)。例外只有兩個,都以「repo 裡完全沒有 IDD 設定檔」為前提:(1)上層設定所在的 git repo 與這個 repo 的 `origin` 是同一個 repository(同一個 repo 的另一份 clone 或 linked worktree,例如 `.claude/worktrees/` 底下的);(2)這個 repo 是 git submodule,上層設定在它的 superproject 裡而且寫了 `"submodules": "off"`。這兩種情況沿用上層設定;(2)的設定沒有寫 `github_repo` 時用 superproject 的 `origin`,不用 submodule 自己的。`origin` 要能讀成主機加恰好兩段路徑,而且主機是 gh 對不帶主機的 `OWNER/REPO` 會問的那一台(`GH_HOST`,沒設就是 `github.com`);本機路徑、路徑更多段的 URL、別的主機都不算,這時回 exit 2,要帶 `--repo`。不在任何 git repo 裡時,walk-up 照舊往上到 `$HOME` 或 `/`。`IDD_CALLER` 環境變數記錄到 manifest `fetched_by` 欄位。

附件網址認兩台主機:`github.com` 與 issue 所在的主機(`--repo HOST/OWNER/REPO` 的主機,沒有就是 `GH_HOST`);每個請求只帶那一台主機的 token。別的主機上看起來是附件的連結不會抓,逐一印在 stderr(`⚠ … links files that this script does not fetch`):那不是「沒有附件」,要告訴使用者,或用對的 `GH_HOST` 重跑(#831)。

完整 script 內容見 [`scripts/process-attachments.sh`](../scripts/process-attachments.sh)。

## Scope(誰在哪一階段做什麼)

| Skill | Action | 用 script 哪個 command |
|-------|--------|-----------------------|
| `idd-issue` | 來源附帶素材 → 交給 `scripts/attach-upload.py`(私有 repo:上傳 release;公開 repo:先不上傳,問一次,#415;別人帳號底下而且沒有 release 的 repo:不自動建立,#430;沒有寫入權:不碰 release,#430。沒上傳的在 issue body 列檔名、大小、SHA-256)+ 下載到 attachment dir | `download` + `attach-upload.py` |
| `idd-diagnose` | Step 1.5 fetch issue 全部 attachment | `download` |
| `idd-implement` | Step 1.2 確認 manifest;偵測 diagnose 後新增 | `check` |
| `idd-verify` | 把 attachment 路徑塞進 reviewer agent prompt | `check` + 用 `attachments/issue-NNN/` 路徑 |
| `idd-close` | 確認 closing comment 引用的檔案還在 disk | `verify` |
| `idd-report` | 報告引用 attachment 用相對 path | `check` |
| `idd-comment` | issue 上已有的 attachment:引用時用相對 path,不主動 fetch。留言引用的外部訊息帶檔案:照下方〈外部來源帶來的檔案〉保留(#415) | `attach-upload.py`(只在外部訊息帶檔案時) |
| `idd-update` / `idd-edit` | 引用 attachment 時用相對 path,不主動 fetch | (不 call script) |
| `idd-list` / `idd-config` | 不分析 issue 內容 | (不適用) |

下游若發現 manifest 缺漏(`check` 回 exit 1) → **不 auto-fetch**,而是輸出警告引導使用者重跑 `idd-diagnose`。理由:下游補抓會 mask 上游 skill 的 bug,讓「忘了處理 attachment」這類錯誤晚被發現。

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
| `idd-issue` Step 4 | `--public-policy skip`，不帶 `--record-file` | 私有 repo：上傳到 attachments release，URL 寫進 issue body。公開 repo（或讀不到是否公開）、或沒有寫入權：不上傳，script 把同一段清單寫進 issue body |
| `idd-comment` | `--public-policy skip --record-file <暫存檔>` | 私有 repo：上傳到 attachments release，stdout 的 URL 寫進留言。公開 repo（或讀不到是否公開）、或沒有寫入權：不上傳，`--record-file` 裡是一段清單（檔名、大小、SHA-256）與原因（公開 repo 時是「公開 repo，未上傳」），把那一段原樣放進留言 |
| 兩個 skill，使用者在這次對話明說要上傳到公開 repo（先前已經說了，或是回答下一節的問題） | `--public-policy upload` | 有寫入權就上傳 |

### 公開 repo：先不上傳，問一次

公開上傳收不回來，所以在公開 repo 上（或讀不到是否公開時）每一個附件都先不上傳，不分來源：第三方的檔案、信件附件、使用者自己貼的截圖都照這一條（維護者 2026-12-19 的決定）。

- **使用者在這次對話已經明說要上傳**：不再問，直接帶 `--public-policy upload`。只說「附上」「記下來」不算；要說的是上傳到那個公開 repo。
- **互動時，`idd-issue`**：先把同一個呼叫加上 `--check` 跑一次（不寫任何東西）。印出 `plan<TAB>ask<TAB>…` 才問，用 AskUserQuestion 把要問的併成一題：哪幾個檔案、哪個 repo、公開之後收不回來；選項是「上傳」與「不上傳，只留清單」。一次執行只問一次：一次建立好幾張 issue 時，先對每個目標 repo 跑 `--check`，再合在一起問。答案決定旗標，接著才做那一次真正的呼叫。沒有回答當成不上傳。
- **互動時，`idd-comment`**：不問。照上表不上傳、留清單，並在回報寫明使用者可以要求上傳。
- **無人值守**（`scripts/lib/unattended-state.sh` 的 `is_unattended`，或 UNATTENDED MODE 指示）：不問、不上傳、不停下。清單留在 issue，報告寫明哪些檔案沒有上傳。

### 別人帳號底下的 repo：不自動建立 release

repo 的 owner 不是執行者的帳號時（組織的 repo 也算），`attachments` release 還不存在就不自動建立：建立 release 會通知那個 repo 的關注者，也收不回來（#430，維護者 2026-12-19 的決定）。由 `scripts/attach-upload.py` 判斷；已經有那個 release 就照常上傳（公開 repo 仍先照上一節）。

- **互動時，`idd-issue`**：`--check` 的 REASONS 有 `new-release` 就在上一節的同一題裡一起問，寫明會在哪個 repo 建立公開可見的 release。使用者同意才帶 `--create-release yes`。只同意上傳、沒同意建立時不帶。
- **互動時，`idd-comment`**：不問，照上一節留清單並在回報說明。
- **無人值守**：不問、不建立、不停下，留清單。

檔案只在 session 暫存裡：私有 repo 的上傳要在同一個 session 做完。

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

`.claude/.idd/attachments/` 含 binary,**預設 commit 進 repo**(因為 attachment 是 issue 審計軌跡的一部分)。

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
- **Reference by path, never by URL**: comment / report 引用 attachment 用 repo 相對 path
- **Failure must be visible**: script `download` 失敗會把 `error` 條目寫進 manifest;skill 必須把警告 surface 給使用者,禁止靜默
- **Downstream never auto-repairs upstream**: 下游 `check` 回 exit 1 → 警告 + 引導回上游,不 silent fallback 到自己 download
- **Storage location is fixed**: `.claude/.idd/attachments/issue-{NNN}/`,skill 不允許各自選位置
- **Script is source of truth**: 機械工作(curl / jq / sha256)由 helper script 處理,SKILL.md 不得 inline 重新實作

## Related rules

- `references/config-protocol.md` — config walk-up search(`.claude/.idd/local.json` 是新主路徑)
- `rules/spectra-bridge.md` — bridge bookmark 在 `.claude/.idd/state/bridge.json`
- `rules/tagging-collaborators.md` — @mention 驗證(與 attachment processing 並行)
