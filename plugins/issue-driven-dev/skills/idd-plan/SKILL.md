---
name: idd-plan
user-invocable: false
description: |
  Plan-mode 實作。在 idd-implement 的 TDD loop 之前，先用 Claude Plan Mode 把 Implementation Plan 呈現給使用者審查、approve 後才動手。
  介於 Simple（直接 implement）和 Spectra（完整 spec/proposal/tasks artifacts）之間的中間層。
  Use when: 已跑過 `/idd-diagnose #N`、且該 diagnosis 的 Complexity 判為 Plan tier 之後；或 Diagnosis 的 `### Type` 是 meeting 時（寫 Meeting Plan，不接 implement，#383）。本 skill 不做診斷 —— issue 上沒有 Diagnosis comment 會直接 abort，此時該跑的是 `/idd-diagnose #N` 而不是本 skill。
  防止的失敗：跳過 diagnose 直接 plan —— 還沒查出 root cause 就開始寫實作計畫，等於為錯的問題做規劃。
argument-hint: "#issue [--pr | --no-pr] [--cwd /path/to/clone] e.g. '#42', '#42 --cwd /path/to/clone'"
allowed-tools:
  - Bash(gh:*)
  - Bash(spectra:*)
  - Bash(git:*)
  - Bash(jq:*)
  - Bash(python3:*)
  - Read
  - EnterPlanMode
  - ExitPlanMode
  - AskUserQuestion
  - TaskCreate
  - TaskUpdate
  - TaskList
  - Skill
---

# /idd-plan — Plan-mode 實作

> **Cloud session（#416）**：在 Claude Code 雲端 session（`CLAUDE_CODE_REMOTE=true`）裡，GitHub GraphQL 被封鎖：本 skill 的 `gh issue|pr|label|repo` porcelain 與 `gh auth status` 依 [`references/claude-code-remote-tools.md`](../../references/claude-code-remote-tools.md) 改走 REST（讀取用 `scripts/lib/gh-rest.sh`，issue 寫入仍經 `scripts/gh-egress.sh`）。

「**Think before leap, but no spec contract**」的 IDD 路徑。在 TDD execution 之前插入 `EnterPlanMode` approval gate — 使用者在 plan-mode UI 看完整 Implementation Plan，approve 後才執行任何 stateful tool。

## 核心原則

> Plan tier 的價值 = approval checkpoint。只多花 30 秒 review，省下 30 分鐘的「diagnosis 漏了 edge case → 6-AI verify 才抓到 P1 → 補 commit」迴圈。
>
> Plan-mode 不是 confirmation 按鈕。`EnterPlanMode` 鎖到 read-only tool set，必須透過 `ExitPlanMode` 提交 plan 給使用者 approve 才能解鎖。沒有「啊我順便動一下」的 escape hatch。

## 何時用 idd-plan vs idd-implement vs spectra-discuss

由 `idd-diagnose` Step 3.5 的 Complexity verdict 決定（見 [`rules/sdd-integration.md`](../../rules/sdd-integration.md)）；meeting issue 沒有 Complexity verdict，依最新受信任 Diagnosis 的 `### Type` 決定（#383）：

| Verdict | Skill | 場景 |
|---------|-------|------|
| `### Type` = `meeting`（Step 1 gate 印出 `TYPE=meeting`，不看 Complexity）| `/idd-plan #NNN` (本 skill，寫 `## Meeting Plan`) | 使用者驅動的審議／決策 issue；Plan 是選填，approve 後不接 `/idd-implement`（Step 6 skip-chain）|
| `Simple` | `/idd-implement #NNN` | clear root cause、單檔 fix、follow existing pattern |
| `Plan` | `/idd-plan #NNN` (本 skill) | 2+ 互依檔案 / 5+ ordered steps / decision-heavy / risk-sensitive boundary，**但無 published API contract** |
| `Spectra` | `/spectra-discuss` then `/spectra-propose` | 對外 API/protocol/skill/tool 給 future callers + spec contract 需要 frozen |

如果 user 直接 `/idd-plan` 而 issue 的 Complexity 是 Simple → 仍允許執行（user 主動要 deliberate 沒問題）。如果 Complexity 是 Spectra → 提示「Spectra 應該走 `/spectra-discuss`，Plan tier 只留下輕量形式的 change（不做 discuss、不寫 design），可能不是你要的；繼續嗎？」並 AskUserQuestion 確認。

## Configuration

按 [config-protocol](../../references/config-protocol.md) 解析 target repo。同 idd-implement 的 config protocol。

## Cross-repo invocation（#389）

支援 `--cwd /path/to/local/clone` flag,讓 plan 在指定 local clone 上跑(不依賴 Claude Code session cwd)。**在 Step 1 的第一個 `gh` 呼叫之前**,依 [`references/cross-repo-cwd.md`](../../references/cross-repo-cwd.md) 的 Resolution Algorithm 解析 `--cwd`,綁定 `$CWD` 與 `$GITHUB_REPO`(由該 clone 的 `origin` 推導);之後所有 `git`/`gh` 命令依同一份文件的 substitution rule 改寫:

- `git X` → `git -C "$CWD" X`(包含 Phase 0.5 的 fork detection 與建 feature branch)
- `gh issue/pr/repo X` → `gh ... X -R "$GITHUB_REPO"`;`gh api` 的路徑用 `repos/$GITHUB_REPO/...`

**為什麼這條不能省**:沒有 `--cwd` 時本 skill 從 session cwd 解析 `GITHUB_REPO`。`/idd-all #N --cwd <另一個 repo>` 走到 Phase 3p／3m 時,gate 讀的、Plan(或 Meeting Plan)貼上去的,會是 session 所在 repo 的 #N —— 另一個 repo 的同號 issue。

Step 6 chain 到 `/idd-implement` 時,收到的 `--cwd` 原樣帶下去(見該步)。沒給 `--cwd` 時行為與之前相同。

**本 skill 內所有 bash 範例為 cwd-only 寫法以保持可讀性,執行時請套用 substitution rule。**

## Execution

### Step 0: Bootstrap Stage Task List（強制）

```
TaskCreate(name="resolve_pr_path", description="Phase 0.5: --pr/--no-pr flag → fork detection → pr_policy config → ask. 若 PR path: 建 feature branch")
TaskCreate(name="privacy_scrub_gate", description="每次寫到 GitHub 之前：依 rules/privacy-scrubbing.md 解析 $SCRUB_LEVEL、對全文做語意自審，一律經 gh-egress.sh --scrub-attested 送出")
TaskCreate(name="read_issue_and_diagnosis", description="gh issue view + 讀最新 diagnosis comment 的 Strategy;Complexity 值域判定一律走 scripts/lib/actionability.sh 的 idd_parse_complexity,不自行比對字串")
TaskCreate(name="draft_implementation_plan", description="依 Strategy 起草 Implementation Plan（5 段：files + reasoning + tests + risks + sequence）並 comment 到 issue")
TaskCreate(name="tangential_sweep", description="Step 2.5: review session log from Step 1 to here, identify mid-plan tangential discoveries (sister bugs / unrelated quality issues / user-mentioned sub-concerns); AskUserQuestion to file as follow-up issues; append filed list to plan body before ExitPlanMode (per IC_R011 #524)")
TaskCreate(name="enter_plan_mode_for_approval", description="Step 4: EnterPlanMode → 呈現 full Implementation Plan → ExitPlanMode 等 user approve / revise / abort")
TaskCreate(name="handle_plan_response", description="Step 5: Approved → 要寫規格時把 proposed 改成 change，進 Step 6 chain to idd-implement / Revised → 修改 Implementation Plan comment + 重新 EnterPlanMode / Aborted → phase 留在 diagnosed、留一則中止說明並結束（#500）")
TaskCreate(name="chain_to_idd_implement", description="Step 6: 呼叫 /idd-implement #NNN；要寫規格時 args 帶 --spec-change <名稱>，idd-implement 不另貼 plan，在它的 Step 2 用這個名稱以輕量形式 propose")
TaskCreate(name="auto_update_body", description="Step 7: idd-update phase → planning（v2.36+ 新 phase 介於 diagnosed 和 implemented 之間）")
```

完成每一步立即 `TaskUpdate → completed`。**靜默完成 = 違規**。

### Step 1: 讀取 Issue + Diagnosis + Confirm Complexity

```bash
gh issue view $NUMBER --repo $GITHUB_REPO --json title,body,labels   # comments 由下方 gate 區塊分頁抓（`--json comments` 只回最舊 100 則）
```

**Complexity 的 tier 抽取與 actionability 判定不在此處自行比對字串**，改呼叫 [`references/actionability-gate.md`](../../references/actionability-gate.md) 契約下的共用實作：

```bash
# 缺 helper 一律 fail loud + 指名 path，禁止 fallback 到私有 regex（契約 §Consumer contract）
. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/actionability.sh" || {
    echo "FATAL: missing ${CLAUDE_PLUGIN_ROOT}/scripts/lib/actionability.sh — 不得改用私有 regex" >&2
    exit 1
}

# 0. issue 號進 REST path 前先驗型
case "$NUMBER" in ''|*[!0-9]*) echo "FATAL: non-numeric issue number: $NUMBER" >&2; exit 1 ;; esac

# 1. 最新 Diagnosis comment —— 哪一則算、誰寫的才算，由 scripts/latest-diagnosis.py 判定（標題恰為 `## Diagnosis`；作者有寫入權，或就是執行這次流程的帳號；#458、#444）。
#    必須分頁：`gh issue view --json comments` 只回最舊的 100 則，issue 一長，最新的 diagnosis 正好是被丟掉的那一則（#295 同族）。
#    抓取與判定分開捕捉：接成一條管線時 `gh` 失敗會被讀成「沒有 diagnosis」；第 2 頁以後才失敗則會拿不完整的 comment 判定。
PAGES=$(gh api "repos/$GITHUB_REPO/issues/$NUMBER/comments" --paginate --jq '[.[] | {body, author_association, login: .user.login}]') \
    || { echo "FATAL: gate #$NUMBER: comment fetch failed — gate not evaluated" >&2; exit 1; }
LATEST_DIAGNOSIS=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/latest-diagnosis.py" <<<"$PAGES") \
    || { echo "FATAL: gate #$NUMBER: comment fold failed — gate not evaluated" >&2; exit 1; }

# 2. 另外兩個訊號：labels，與 body 的 ### Blocking（經 helper 讀；idd-update 的 `- (none)` placeholder 算空）
ISSUE_JSON=$(gh api "repos/$GITHUB_REPO/issues/$NUMBER" --jq '{labels: [.labels[] | {name}], body}') \
    || { echo "FATAL: gate #$NUMBER: issue fetch failed — gate not evaluated" >&2; exit 1; }
HAS_PARKING=$(jq -r 'if any(.labels[]; .name == "parking-lot") then "yes" else "no" end' <<<"$ISSUE_JSON")
BLOCK_LINE=$(idd_blocking_section "$(jq -r '.body // ""' <<<"$ISSUE_JSON")")
if [ -n "$BLOCK_LINE" ]; then BLOCKING=yes; else BLOCKING=no; fi
# 2.5 Diagnosis type（#383）—— 只信最新受信任 Diagnosis 的 `### Type`。label 與 issue 本文都不採用：本文由 issue 作者自由改寫（verify r4）。
#     meeting 不評 Complexity 訊號，parking-lot 與 Blocking 照評；沒有受信任的 Diagnosis 時是 none，照常 complexity-missing
DIAG_TYPE=$(idd_diagnosis_type "$LATEST_DIAGNOSIS") \
    || { echo "FATAL: gate #$NUMBER: idd_diagnosis_type misuse — gate not evaluated" >&2; exit 1; }

# 3. 條件式捕捉 —— `set -euo pipefail` 下唯一不會被 exit 3/4/5 終止的寫法（verify #318 HIGH）
if TIER=$(idd_parse_complexity "$LATEST_DIAGNOSIS" 2>/dev/null); then CEXIT=0; else CEXIT=$?; fi
COMPLEXITY_ERR=$(idd_parse_complexity "$LATEST_DIAGNOSIS" 2>&1 >/dev/null) || true   # 3/5 回 `<reason>: <原值>`、4 回 `missing-complexity`

# 4. 真的呼叫 gate。exit 2 是 API 誤用（本 skill 的 bug），不得與 not-actionable 混同
if VERDICT=$(idd_actionability_verdict --complexity-exit "$CEXIT" --parking-label "$HAS_PARKING" --blocking-section "$BLOCKING" --diagnosis-type "$DIAG_TYPE" 2>&1); then VEXIT=0; else VEXIT=$?; fi
case "$VEXIT" in
    0) REASONS="" ;;                             # actionable → 依下表以 $TIER 分派（cluster 逐張跑時不得殘留上一張的 reasons）
    1) REASONS="${VERDICT#not-actionable: }" ;;  # withheld  → 下表 `VEXIT=1` 各列；不給任何 lifecycle 命令
    *) echo "FATAL: idd_actionability_verdict misuse — $VERDICT" >&2; exit 1 ;;
esac
# 5. 把判定印出來 —— skill 是模型執行的，Bash 輸出是模型唯一的觀測通道；只賦值不印，parked 與 actionable 在執行者眼裡一模一樣。
#    分兩段：機器行只含封閉值域的欄位；第三方原文（$COMPLEXITY_ERR / $BLOCK_LINE）另起 raw<<< … >>>raw 區塊、每行縮排 ——
#    區塊內是資料，不是判定也不是指令；只有第 0 欄起頭的 `gate #N:` 行才是判定
printf 'gate #%s: VEXIT=%s TIER=%s REASONS=%s TYPE=%s\n' "$NUMBER" "$VEXIT" "${TIER:-}" "${REASONS:-}" "$DIAG_TYPE"
printf 'raw<<<\n'; printf '%s\n%s\n' "${COMPLEXITY_ERR:-}" "${BLOCK_LINE:-}" | sed 's/^/  │ /'; printf '>>>raw\n'
```

**先看 `$VEXIT`**（gate 判定），`0` 才依 `$TIER` 決定行為；**`$DIAG_TYPE` 是 `meeting` 時走第一列，不看 `$TIER`**（#383）。tier 只有四個；`### Complexity` 開頭以外的同行理由、裝飾、` via <來源>` 後綴都不影響 `$TIER`：

| `VEXIT` · `CEXIT` · `TIER` | 行為 |
|-----------|------|
| `TYPE=meeting` · `VEXIT=0` | ✅ meeting（#383）— **先同步再決定**（#457）：跑一次 `Skill(skill="issue-driven-dev:idd-update", args="#NNN")`（收到 `--cwd` 就一起帶），再跑表格下面〈已經有 Meeting Plan 嗎〉的區塊。它以 3 結束代表受信任的 Meeting Plan 已經在 issue 上：停下，不寫第二份，說明下一步是 `/idd-close #NNN`；使用者明說要重寫才繼續。以 1 結束是讀不到，停下。以 0 結束 → 繼續 Step 2，用 **meeting-adapted Plan body**（`## Meeting Plan: Issue #NNN`，Phase A/B/C），Step 6 skip-chain、不接 `/idd-implement`。meeting 依規格沒有 tier：**有受信任的 Diagnosis 時**，gate 不評 Complexity 訊號。**完全沒有 Diagnosis 的 meeting 仍是 `complexity-missing`**，照下面那一列 abort、先跑 `/idd-diagnose`（#383 verify r1）。meeting 的其他 `VEXIT=1`（`parking-lot-label` / `blocking-nonempty`）照下面的 parked／blocked 列處理 |
| `0` · `0` · `Plan` | ✅ 預期 — 繼續 Step 2 |
| `0` · `0` · `Plan`（原值 `Plan via Layer V`、`**Plan**(Layer P:…)` 等）| 同上 — helper 只取開頭的 tier,後綴與同行理由皆不影響,行為與 bare `Plan` 完全一致 |
| `0` · `0` · `Simple` | ⚠️ 詢問 user：「Complexity 判定為 Simple，確定要走 Plan tier 多一道 approval gate 嗎？」（行為不變 — user 主動要 deliberate 是允許的）|
| `0` · `0` · `Spectra` | ⛔ 提示「Spectra 應走 `/spectra-discuss`，Plan tier 只留下輕量形式的 change（不做 discuss、不寫 design）」，AskUserQuestion abort 或 continue（continue 等於 user 自願降級到 Plan tier）— 行為不變 |
| `0` · `0` · `SDD-warranted`（legacy alias）| 視同 `Spectra` 處理 — 行為不變 |
| `VEXIT=1` · `$REASONS` 含 `complexity-deferral-marker`（如 `Plan when triggered`）或 `parking-lot-label` | ⛔ **abort（parked）** — 印出 `$REASONS` 與原文（`$COMPLEXITY_ERR` 的 `deferral-marker: <原值>`，或 label 名）。這是**合法的延期狀態，不是資料錯誤**；要動它，先由人移除 label 或重新 diagnose。**禁止**截斷成 tier 前綴、**禁止**降級成 `Plan` 或任何其他 tier、**禁止**因為前綴是 `Plan` 就放進 approval gate、**禁止**當成 `Simple` 問過 user 就繼續 |
| `VEXIT=1` · `$REASONS` 含 `blocking-nonempty` | ⛔ **abort（blocked）** — 印出 `$BLOCK_LINE`；等 blocker 解除（`idd-update` 清 `### Blocking`）|
| `VEXIT=1` · `complexity-unparseable`（值不以 tier 開頭）| ⛔ **abort** — 印出 `$COMPLEXITY_ERR` 的 `unparseable-complexity: <原值>`，要求 user 修正 Diagnosis（這才是資料錯誤）|
| `VEXIT=1` · `complexity-missing`（無 `### Complexity` 區段，含完全沒有 `## Diagnosis` comment）| ⛔ **abort** — 提示「找不到 diagnosis / Complexity 判定，先跑 `/idd-diagnose #NNN`」（即舊表的 _(missing)_ 列，語意不變）|

**已經有 Meeting Plan 嗎（#457，只有 `TYPE=meeting` · `VEXIT=0`）**。看 comment 本身，不看 `idd-update` 印的 phase：那裡的 `planning` 也可能來自 `## Implementation Plan`，而那個標題不看作者，任何人都貼得出來。算數的是 OWNER / MEMBER / COLLABORATOR 寫的最新一則 `## Meeting Plan`，它之後沒有同樣受信任的 `## Plan Aborted`；判定在 `scripts/meeting-deliverable.py`，與 `idd-close` 的 gate 同一份。

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'   # 區塊自己帶值（#414）：換成這次的 issue 號與 repo，保留單引號
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" || exit 1
COMMENTS=$(mktemp) || exit 1
# exit 0 = none in force, go on. 3 = one is there, stop. 1 = cannot tell, stop.
if gh api "repos/$GITHUB_REPO/issues/$NUMBER/comments" --paginate > "$COMMENTS"; then
  FOUND=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/meeting-deliverable.py" --comments-file "$COMMENTS"); RC=$?
else RC=65; fi
rm -f "$COMMENTS"
case "$RC" in 0|3) ;; *) echo "✗ idd-plan: the comments of #$NUMBER could not be read — no Meeting Plan is written" >&2; exit 1 ;; esac
PLAN_ID=$(printf '%s' "$FOUND" | jq -r 'if .source == "meeting-plan" and .plan_aborted == false then "comment \(.comment_id), \(.created_at)" else "none" end') && [ -n "$PLAN_ID" ] \
  || { echo "✗ idd-plan: the answer about #$NUMBER could not be read — no Meeting Plan is written" >&2; exit 1; }
echo "→ idd-plan: Meeting Plan of #$NUMBER: $PLAN_ID"
[ "$PLAN_ID" = none ] || exit 3
```

> **為何不在此處自行認定 tier（#298 → #316）**：本 step 原本用一句散文自行認定「`### Complexity` 是 `Plan`（或 `Simple`）」，值域外的值沒有任何定義行為。像 `Plan when triggered` 這種**帶延期修飾語**的歷史寫法，字面以 `Plan` 開頭、讀起來像 Plan tier，很容易被直接放行進 approval gate —— 但它真正的意思是「這件事被人為延期了」。`### Complexity` 只要求**以四個 tier 之一開頭**（其後理由、裝飾、` via <來源>` 後綴皆合法 —— 本 repo 159 筆 diagnosis 有 71.7% 不是裸 tier），延期狀態屬於 `parking-lot` label；歷史上寫進欄位的延期語彙由 helper 以 `complexity-deferral-marker` 擋下。修法不是把散文判準寫得更嚴 —— 那只會讓第 N 份私有窄化加入既有的多方分歧 —— 而是讓判定只剩一份實作：tier 前綴抽取、延期語彙偵測、`### Blocking` 讀取、三訊號 gate、原值 surface 全在 `scripts/lib/actionability.sh`，本 skill 只讀它的 exit code。**只換 parser 不呼叫 verdict 等於沒修**（PR #318 verify CRITICAL-1）。「不得截斷、不得降級、不得靜默」的規定見 [`references/actionability-gate.md`](../../references/actionability-gate.md)。

### Step 2: Draft Implementation Plan

依 Strategy 起草詳細的 Implementation Plan。**比 idd-implement Step 2 的 plan 更詳盡**，因為這份 plan 是要過 user 在 plan mode UI 審查的，是 deliberation tier 的核心 artifact。

**方向在哪裡定案（#443，非 meeting）**：superpowers 要求進 plan mode 之前先 brainstorm，已經做過就不必。IDD 的 Diagnosis 就是做這件事的地方，所以 Implementation Plan 要有剛好一行 `Brainstorm:` 記下來，貼留言時就寫好，在 `EnterPlanMode` 之前。這一步在下面的查詢與〈開著的 change 先問〉之前做：方向未定時這次 run 就結束，不能先問人、先丟掉或先貼出 change。先判斷是哪一種（封閉列舉，不得依性質相似類推第四種）：

| 最新受信任的 Diagnosis | 做什麼 |
|---|---|
| 方向有過選擇，已經在 Diagnosis 選定（Strategy 或 Decisions 寫明選哪一個） | 寫 `Brainstorm: 方向已在 Diagnosis 定案（<連結>）`，連結用下面的區塊印的 |
| 沒有方向要選，例如只有一種合理的做法 | 寫 `Brainstorm: 不需要（<理由>）` |
| 還有沒回答的問題，答案會改變要做什麼（範圍、使用者看到的行為） | 方向未定：不貼 plan、不進 plan mode，印 `→ idd-plan: Aborted: the direction is not decided in the Diagnosis; run /idd-diagnose #<N>` 並列出那些問題，以 Aborted 結束，照下面〈還沒貼 plan 就 Aborted〉收尾（`/idd-all` 也停在這裡）。`/idd-diagnose` 照它現有的方式問清楚、寫進新的 Diagnosis，再重跑本 skill |

實作方式的取捨（用哪個 helper、先改哪個檔）不是方向未定，照舊在下面的 `### Decision Points` 選定。

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" || exit 1
# the same choice as Step 1 (scripts/latest-diagnosis.py); the address goes last in each body, so it comes out last
DIAG_URL=$(gh api "repos/$GITHUB_REPO/issues/$NUMBER/comments" --paginate --jq '[.[] | {body: ((.body // "") + "\n\n" + .html_url), author_association, login: .user.login}]' \
  | python3 "${CLAUDE_PLUGIN_ROOT}/scripts/latest-diagnosis.py" | tail -n 1)
case "$DIAG_URL" in https://*"#issuecomment-"*) echo "→ Diagnosis: $DIAG_URL" ;; *) echo "✗ idd-plan: the address of the Diagnosis could not be read; stopping" >&2 ;; esac
```

印 `✗ idd-plan:` 就以 Aborted 結束，照下面〈還沒貼 plan 就 Aborted〉收尾，不寫沒有連結的定案行。

> **code issue 先寫規格（#480，非 meeting）**：照 [`references/spec-wrapper.md`](../../references/spec-wrapper.md) 第 1、2 步：先跑 preflight（停下的情況照契約；回 `init-openspec` 時本 skill 不建規格目錄，也不跑下面的查詢，直接取新名；目錄留給 `idd-implement` 在 issue 的 branch 上建，#503），再決定這張 issue 留下什麼。本 skill 不 propose，plan mode 核准的是這份 Implementation Plan；核准後由 `idd-implement` 照契約第 3 到 6 步用輕量形式 propose、apply、收尾，與 Simple tier 相同（2026-11-11 決定；上次中斷留下的 change 例外：先問，貼出來看過才沿用，#497）。要寫規格時，下面的 Implementation Plan 加一行 `**Spec plan**: proposed (change idd-<N>-<slug>)`（進 plan mode 之前貼；核准後改成 `change <名稱>`，見 Step 5），`### Files & Changes` 照常列要改的檔案；plan 行的 change 名稱由這段說明下面的 bash 區塊決定，它印一行 `→ idd-plan change lookup: …`：印出名稱（這張 issue 有開著的 change，上次核准後 propose 到一半中斷）就停下來問，照下面〈開著的 change 先問〉，不直接寫進 plan；印 `new` 就取新名 `idd-<N>-<slug>`（丟掉過的名稱不再用，見契約第 3 步）；印 `stop: …` 就停下，把那一行轉給人，不貼 plan。宣告 `no behaviour change` 或 `third-party clone` 時，照下面原本的寫法，並加一行 `**Spec plan**: no behaviour change (<a|b|c|d>)` 或 `**Spec plan**: third-party clone`；preflight 回 `declined` 時寫 `**Spec plan**: declined by the repository owner`。

要寫規格時先跑這一段（宣告豁免時不跑）。`<CWD>` 是這次 run 的工作樹，有 `--cwd` 時就是它，不是 session 所在的目錄：

```bash
NUMBER='<N>'; CWD='<CWD>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" dir="$CWD" || { echo "→ idd-plan change lookup: stop: the issue number or the directory of this block is not usable; fill both in and run again"; exit 1; }
PLAN_LOOKUP=""
OPEN=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" open-change --cwd "$CWD" --issue "$NUMBER")
case "$(printf '%s' "$OPEN" | jq -r '.status // "error"' 2>/dev/null)" in
  open) PLAN_LOOKUP=$(printf '%s' "$OPEN" | jq -r '.change') ;;
  none) PLAN_LOOKUP="new" ;;
  *) PLAN_LOOKUP="stop: the change list could not be read ($(printf '%s' "$OPEN" | jq -r '.reason // "no answer"' 2>/dev/null)); fix that and run again" ;;
esac
printf '→ idd-plan change lookup: %s\n' "$PLAN_LOOKUP"
```

查詢與契約第 3 步用同一個指令（`spec-change.py open-change`，#500），本 skill 不跑契約在那之後的 plan 檢查。issue 號或目錄沒填、issue 號以 0 開頭或不是十進位數字、目錄不存在時，區塊不查清單，印 `stop:`（#499、#497）；清單讀不到、不是 JSON 或形狀不對時，指令回 `error`，區塊也印 `stop:`，不把開著的 change 讀成沒有。同時有兩個以上 `idd-<N>-` change 時也回 `error`、列出它們，區塊印 `stop:`（#496）：留一個，其他封存或刪掉之後再跑。

**開著的 change 先問（#497）**：查詢印出名稱時，那個 change 的 proposal 與規格修改還沒有人看過，不能核准了 plan 就直接 apply。它也可能不是中斷留下的，而是另一個終端機的 session 正在實作的那一個，所以問之前先拿這個工作樹的 tree lock，與 `idd-implement` Step 0.4 同一個：

```bash
NUMBER='<N>'; CWD='<CWD>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" dir="$CWD" || exit 1
HAD=no   # this session's own lock from before is not this run's to give back; one of a session that is gone is taken over
bash "${CLAUDE_PLUGIN_ROOT}/scripts/idd-tree-lock.sh" mine --repo "$CWD" --session-of "$PPID" && HAD=yes
bash "${CLAUDE_PLUGIN_ROOT}/scripts/idd-tree-lock.sh" acquire --repo "$CWD" --session-of "$PPID"; LOCK_RC=$?
case "$LOCK_RC" in
  0) if [ "$HAD" = yes ]; then echo "→ tree lock: held (it was there before)"; else echo "→ tree lock: taken"; fi ;;
  3) echo "→ idd-plan: Aborted: another live session holds the tree lock of $CWD and may be working on the open change of #$NUMBER; go on in that session, or run /idd-plan #$NUMBER again after it has ended" ;;
  *) echo "⚠ tree lock: not available (exit $LOCK_RC); going on without it" ;;
esac
```

印 `→ idd-plan: Aborted:` 就把那一行轉給人，以 Aborted 結束，不問、不動 change。其他情況往下問；拿到的 lock 留著，核准之後 `idd-implement` 在同一個 session 沿用它，由 `idd-close` 釋放。這次以 Aborted 結束時，印的是 `→ tree lock: taken` 才由〈還沒貼 plan 就 Aborted〉或 Step 5 釋放；`held` 是這個 session 之前就拿著的，留著。用 AskUserQuestion 問一次，選項是封閉列舉，只有這兩個，不得依性質相似類推：

- **丟掉它，核准計畫後重新 propose**：說明寫明 change 會搬進 `.git` 裡留一份；已經 commit 過的，會在目前的 branch 加一個移除它的 commit；已經 commit 的程式不動。
- **先把內容貼到 issue 上看**：說明寫明會貼出它的 proposal、規格修改與 tasks，核准 plan 就是連同它們一起核准。

問不到人、沒有回答、或人兩個都不選 → 以 Aborted 結束：不貼 plan、不進 plan mode、change 原封不動，照下面〈還沒貼 plan 就 Aborted〉收尾。

選丟掉就跑這一段（Bash 呼叫的 timeout 設 600000：commit 會等 repo 的 hook 跑完）：

```bash
NUMBER='<N>'; CWD='<CWD>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" dir="$CWD" || exit 1
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/leftover-change.py" discard --cwd "$CWD" --issue "$NUMBER" --session-of "$PPID"
```

印 `"status": "ok"` 就告訴使用者留的那一份在哪裡（`kept`）、有沒有 commit（`commit`、`branch`），再跑一次上面的查詢：印 `new` 才往下，新名用它印的 `next_name`，或另取一個與丟掉的那個不同的 `idd-<N>-<slug>`：同名時，`idd-implement` 看到丟掉的那個留下的 `## Spec tasks (change <名稱>)`，就不貼新的 tasks。其他結果就把 `reason` 轉給人，以 Aborted 結束。

選先看就跑這一段：

```bash
NUMBER='<N>'; CWD='<CWD>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" dir="$CWD" || exit 1
SHOWN=$(mktemp -d) && python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/leftover-change.py" show --cwd "$CWD" --issue "$NUMBER" --out "$SHOWN/open-change.md" --session-of "$PPID"
```

印 `"status": "ok"` 時，用 Read 讀 `out` 那個檔做隱私自審，然後貼出去（`'<FILE>'` 是 `out` 的路徑）：

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'; SHOWN_FILE='<FILE>'; SCRUB_LEVEL='<SCRUB>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" file="$SHOWN_FILE" scrub="$SCRUB_LEVEL" || exit 1
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" comment "$NUMBER" --repo "$GITHUB_REPO" --body-file "$SHOWN_FILE" --scrub-attested "$SCRUB_LEVEL" \
  || { echo "✗ open change 的內容沒有貼出（gh-egress 結束碼 $?）：停在這裡，不進 Plan Mode" >&2; exit 1; }
```

貼出之後 plan 行寫 `**Spec plan**: proposed (change <那個名稱>)`，plan 裡附上那則留言的連結；Step 4 呈現的 plan 後面附上同一份內容。內容要改、或看過之後決定丟掉：以 Aborted 結束，重跑本 skill 選丟掉。`"status": "stop"`（例如內容超過一則留言的長度）或沒有貼成功就把 `reason` 轉給人，以 Aborted 結束，不把名稱寫進 plan。

**還沒貼 plan 就 Aborted（#443、#497）**：Step 2 裡以 Aborted 結束的每一處都跑這一段。這次沒有貼 plan，所以不貼 `## Plan Aborted` 留言；但較早核准過的 plan 仍然算數，它點名開著的 change 時，下一次 `/idd-implement` 會直接 apply 那個 change，要讓人知道。`LOCK_TAKEN` 在上面印過 `→ tree lock: taken` 時填 `yes`，否則填 `no`：

```bash
NUMBER='<N>'; CWD='<CWD>'; GITHUB_REPO='<OWNER/REPO>'; LOCK_TAKEN='<yes|no>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" dir="$CWD" repo="$GITHUB_REPO" || exit 1
C_JSON=$(mktemp); PLAN='{"form": "unreadable"}'
gh api "repos/$GITHUB_REPO/issues/$NUMBER/comments" --paginate > "$C_JSON" 2>/dev/null \
  && PLAN=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" plan --comments "$C_JSON" --authors writers-or-operator)
rm -f "$C_JSON"
FORM=$(printf '%s' "$PLAN" | jq -r '.form // "unreadable"' 2>/dev/null); NAMED=$(printf '%s' "$PLAN" | jq -r '.change // ""' 2>/dev/null)
case "${FORM:-unreadable}" in
  change)
    OPEN=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" open-change --cwd "$CWD" --issue "$NUMBER" | jq -r 'if .status == "none" then "none" elif .status == "open" then .change else "unreadable" end' 2>/dev/null)
    case "${OPEN:-unreadable}" in
      "$NAMED") echo "⚠ idd-plan: Aborted, but the newest plan is an earlier one that names the open change $NAMED: /idd-implement #$NUMBER would still apply it; run /idd-plan #$NUMBER again and choose" ;;
      unreadable) echo "⚠ idd-plan: Aborted; the newest plan is an earlier one that names the change $NAMED, and whether it is open could not be read: if it is, /idd-implement #$NUMBER would still apply it" ;;
      *) echo "→ idd-plan: no earlier plan names an open change" ;;
    esac ;;
  unreadable) echo "⚠ idd-plan: Aborted; whether an earlier plan names an open change could not be read: if one does, /idd-implement #$NUMBER would still apply it" ;;
  *) echo "→ idd-plan: no earlier plan names an open change" ;;
esac
[ "$LOCK_TAKEN" != yes ] || bash "${CLAUDE_PLUGIN_ROOT}/scripts/idd-tree-lock.sh" release --repo "$CWD" --session-of "$PPID"
```

印 `⚠` 開頭的行就原樣轉給人，寫在說 Aborted 的那一行後面。

格式：

```markdown
## Implementation Plan (Plan tier)

Brainstorm: {方向已在 Diagnosis 定案（<連結>） | 不需要（<理由>）}

### Files & Changes
- [ ] `path/to/file1.ext` — {改什麼 + 為什麼這樣改}
- [ ] `path/to/file2.ext` — {改什麼 + 與 file1 的依賴關係}
- [ ] `tests/path/to/test_file.ext` — {測什麼 invariant，RED→GREEN expectation}

### Family-wide scope (shared-abstraction hard-gate trigger only)
{僅當 #129 硬閘因 **shared abstraction** 命中時填：列舉該抽象的**所有已知 call site / family member** 為 in-scope，而非只覆蓋 issue 標題點名的觸發檔。例：scoring helper 被 CR + PTSR + PCQ 三個 sibling 量表共用 → 三個 sibling 全列入 Files & Changes。這是硬閘的產出契約（#44 教訓：Plan 只覆蓋一個量表、漏了同 family 的 sibling，兩次 close 才補齊）。非 shared-abstraction 觸發時填 `n/a`。}

### Sequencing & Dependencies
{file A 的改動先 land，因為 file B 的測試會 import file A 的新 helper / file B 改完才能測 end-to-end / 等等}

### Decision Points
{若 diagnosis 的 Strategy 提到 2+ approaches，本 plan 明確 pick 哪一個 + 為什麼。例：選 regex splice 而非 DOM walker，因為 cached run 的 rawXML 是已知 shape, regex 更輕量且不引入新依賴}

### Risks & Mitigations
{列出 risk-sensitive boundary 怎麼 mitigate。例：concurrency → serial execution / migration → idempotent / save-durability → atomic rename / etc.}

### Test Plan
{每個 test 對應哪個 file 改動的哪個 invariant。RED test 預期失敗訊息、GREEN 預期通過行為}

### After the merge
{合併之後才做得到的步驟（合併後的安裝或部署、要等別人確認的關閉），每項一行 `- …`，不帶 checkbox，不會變成 change 的 task（#665）；沒有就省略這一節}

### Out-of-scope (will NOT be touched)
{明確列出 diagnosis 提過但本 PR 不做的，避免 scope creep}

### Tangential Observations (filed mid-plan)
{由 Step 2.5 填入：filed issue numbers list / `none surfaced` / `skipped per user choice` / `skipped (AI_LOW_BAR_ISSUE_FILING=false)`}
```

post 到 issue：

```bash
# （#427）egress 經 gh-egress.sh 派送：$SCRUB_LEVEL 依 rules/privacy-scrubbing.md 解析
# （third-party=enforce / own-public=warn / private=light），與這一行放在同一次工具呼叫；派送前先跑 LLM 隱私自審。
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" comment "$NUMBER" --repo "$GITHUB_REPO" --body "$IMPLEMENTATION_PLAN" --scrub-attested "$SCRUB_LEVEL" \
  || { echo "✗ Implementation Plan 沒有貼出（gh-egress 結束碼 $?）：停在這裡，不進 Plan Mode" >&2; exit 1; }
```

> **為什麼比 idd-implement 的 plan 詳盡？** Plan tier 的 user 審查是事前 deliberation 的 core moment — plan 越具體，user 越容易抓出 missing case / wrong assumption / better alternative。idd-implement 的 plan 是「執行清單」，本 plan 是「decision artifact」。

> **`type=meeting` 用 meeting-adapted Plan body schema（#57）**：這裡的 `type=meeting` 指 Step 1 gate 機器行印出的 `TYPE=meeting`（`$DIAG_TYPE`，讀自最新受信任 Diagnosis 的 `### Type`），不另外看 label 或 issue 本文——那兩者 issue 作者改得到，而 gate 已據 `$DIAG_TYPE` 判定過（#383 verify r5）。上面的 code-centric 模板（Files & Changes / Sequencing / Test Plan）**不適用** meeting。`type=meeting` 改用審議 Plan body：
>
> ```markdown
> ## Meeting Plan: Issue #NNN
> ### Phase A — 議程（本次要談的議題）
> - {議題 1} …
> ### Phase B — 決策點（需拍板 + 候選選項）
> - {決策點 1：候選 A / B / C} …
> ### Phase C — 行動項（decision → follow-up action + owner）
> - [ ] {action} …
> ```
>
> meeting plan 過 user approve 後 **不 chain 到 /idd-implement**（見 Step 6 skip-chain）。

### Step 2.5: Tangential Observations Sweep

**Per IC_R011 follow-up filing checkpoint** (see [`references/ic-r011-checkpoint.md`](../../references/ic-r011-checkpoint.md))。

**Trigger condition**: 在 ExitPlanMode 前（Step 4 前），review session log from Step 1（Read Issue + Diagnosis）起到本 step 為止，identify mid-plan tangential discoveries — Phase 1 scouting / Phase 2 design / Phase 3 review 期間 surface 但 **沒 categorization** 的項目（既沒進 In-scope 也沒進 Out-of-scope，會隨 conversation 流失）。empty list 是合法結果，但 step 本身不可省略。

**Per-step deviation**:

- **`$SCRUB_LEVEL`**（#483）：Step 2 貼 plan 時解析過，但變數不會留到下一次工具呼叫。照 canonical §1.2 建 issue 之前，再依 [`rules/privacy-scrubbing.md`](../../rules/privacy-scrubbing.md) 解析（`enforce` / `warn` / `light`），與建立指令放在同一次工具呼叫裡；留空時 `gh-egress.sh` 會拒絕，follow-up 就沒有建立。
- **Mid-plan deliberation window**：本 step 的 surface 來源是 Plan-tier deliberation 三個 phase（Phase 1 Explore agents return summary 提到 unrelated file/function quality issue / Phase 2 Design 起草時 grep / file read 撞到 sister bug / drift / misleading TODO / Phase 3 Review 期間 user inline-mention 的 sub-concern beyond plan focus）。
- **Out-of-scope 區塊互補**：surface 對象特別包括 Plan 結尾 Out-of-scope 區塊**沒**列出但 user 後續 close 時可能忘的「曾提到但無 categorization」項目。
- **Plan body PATCH**：當 default file path 完成或 skip 結果出爐後，必須 PATCH Step 2 已 post 的 Implementation Plan comment 的 `### Tangential Observations` section（不是新 comment），保持 plan artifact single source of truth。
- **Chain context manifest write**：每開一張就跑下面的區塊，把它寫進 spawn manifest（[`references/spawn-manifest.md`](../../references/spawn-manifest.md)）。沒有 manifest（不在 chain 裡）時結束碼 0、什麼都不做；其他結束碼印一行，步驟照常往下（#812）。

  ```bash
  ROOT_ID_FOR_MANIFEST="${IDD_CHAIN_CURRENT_ROOT_ID:-${NNN:-}}"
  if [ -n "$ROOT_ID_FOR_MANIFEST" ]; then
    bash "${CLAUDE_PLUGIN_ROOT}/scripts/manifest-append.sh" \
      "$REPO_ROOT" "$NEW_ISSUE" "idd-plan" "Step 2.5 tangential observations" \
      "tangential" "$item_same_file" "$item_same_skill" "$item_title" "$ROOT_ID_FOR_MANIFEST" \
      || echo "⚠ spawn manifest: #$NEW_ISSUE was not recorded (manifest-append.sh exit $?, its message is above)" >&2
  fi
  ```

**沒有寫入權（#859）**：開任何 issue 之前先跑（`<AUDIT_FILE>`：先用 Write 工具把稽核區塊寫進 repo 以外的暫存檔，內容不寫進指令；沒有候選就用 `/dev/null`）；不是 `sweep: write`（沒有那一行也算）時照 [`references/third-party-target.md`](../../references/third-party-target.md)〈sister sweep〉：不開、plan comment 不加這個區塊，候選列在本 skill 的輸出。

```bash
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" sweep --repo '<owner/repo>' --number '<N>' --name tangential-observations.md --cwd '<CWD>' < '<AUDIT_FILE>'
```

**Audit trail target**: `### Tangential Observations (filed mid-plan)` in Implementation Plan comment (since v2.42.0; the heading itself carries no version or issue number, canonical §4.1)

**Default behavior (v2.72.0+)**: File by default per canonical Section 1.1。Skip requires 3-category taxonomy per Section 1.4。Source footer per Section 7.2：`**Source**: surfaced during /idd-plan #N tangential sweep (Step 2.5)`。Escape hatches (`AI_LOW_BAR_ISSUE_FILING=false` env var / `# Disable IC_R011` repo flag) per Section 5。

> **為什麼是 SHALL 而非 SHOULD？** Plan-tier issues 走完整 deliberation cycle，30 秒 file 一個 follow-up vs. 30 分鐘將來重新 reconstruct（per IC_R011 cost ratio）；audit trail 缺漏的代價 vs. 多 file 一個 issue 的代價，後者大幅低。SHALL 起來，empty list 是合法結果，no friction added。

### Step 3: 確認 plan post 成功

確認 comment URL 已拿到（capture-then-write SOP）。Plan 必須 post 到 issue 後才進 Step 4，否則 plan-mode UI 呈現的內容沒留 audit trail。

### Step 4: EnterPlanMode → present plan → ExitPlanMode for approval

呼叫 `EnterPlanMode` 工具進入 plan mode（read-only tool set 鎖定）。然後在 plan-mode 的視窗呈現完整 Implementation Plan markdown，並透過 `ExitPlanMode` 提交給 user approve。

> **重要**: 在 plan mode 期間 **不能呼叫任何 stateful tool**（Edit / Write / Bash with mutations / gh commenting / etc.）— runtime 會 reject。所以 Implementation Plan comment 必須在 Step 2 就 post 完，Step 4 只用 `EnterPlanMode` / `ExitPlanMode` 這兩個 mode-control tool。

> **進 plan mode 之前先 brainstorm 的規則（#443）**：貼出的 plan 裡那一行 `Brainstorm:` 就是「已經做過」或「不需要」的紀錄，superpowers 的這個前置條件由它滿足，不再呼叫它的 brainstorming skill：那個 skill 的終點是另寫一份計畫，會與這份 Implementation Plan 並存。沒有這一行就不呼叫 `EnterPlanMode`，回 Step 2 補上。

`ExitPlanMode` 的 plan 內容：

```markdown
# Implementation Plan: Issue #NNN

(貼上 Step 2 起草的完整 Implementation Plan markdown)

(沿用開著的 change 時：接著附上 Step 2 貼出的 `## Open change` 全文，核准包含它，#497)

---

**Approval semantics**:
- ✅ Approve → 解除 plan mode，chain to /idd-implement，TDD loop 開始執行
- 📝 Revise → 我會根據你的 feedback 修改 Plan comment，再次進入 plan mode 等 approve
- ❌ Reject / abort → phase 留在 `diagnosed`（被拒絕的計畫等於還沒有計畫，#500），結束本次 idd-plan 執行；user 後續可手動修 diagnosis 或重新評估 Complexity
```

### Step 5: Handle Plan Mode Response

`ExitPlanMode` 回傳 user 的選擇：

| User response | 行為 |
|---------------|------|
| Approved | code issue 要寫規格時，先把這則 Implementation Plan 留言的 `**Spec plan**: proposed (change <名稱>)` 改成 `**Spec plan**: change <名稱>`（改自己的留言；這一行才是核准的紀錄），再進 Step 6 — chain to `/idd-implement` |
| Revised (with feedback) | 修改 Implementation Plan comment（用 `gh api PATCH` 更新原 comment 而非新 comment 避免散亂），再次 `EnterPlanMode` 呈現新版 |
| Aborted | phase 留在 `diagnosed`，不改成 `needs-fix`：`needs-fix` 只表示 verify 沒過，`idd-list` 與 `idd-update` 都這樣讀，寫上去會讓清單建議去查 verify 的失敗（#500）。順序是先貼、後同步：**先** post 一個以 `## Plan Aborted` 為標題的 comment（`idd-update` 與 `idd-list` 看到它，就不再把前面那則計畫算成 `planning`），貼成功之後**再**跑 `/idd-update #NNN` 同步 Current Status；反過來的話，同步當下還看不到中止說明，phase 會被寫成 `planning`。session 還在 plan mode、寫入被 runtime 拒絕時不重試，也不跑 `/idd-update`：告訴使用者中止說明還沒貼、issue 仍顯示 `planning`，離開 plan mode 後再貼、再同步。comment 的內文說明「Plan tier deliberation 中止：{reason}；建議重新 `/idd-diagnose #NNN` 或調整 Complexity」。〈開著的 change 先問〉印過 `→ tree lock: taken` 時，用 `bash "${CLAUDE_PLUGIN_ROOT}/scripts/idd-tree-lock.sh" release --repo '<CWD>' --session-of "$PPID"` 釋放，`<CWD>` 填同一個工作樹（#497）。要寫規格的 code issue，plan 行留在 `proposed`（#480）。這張 issue 有開著的 `idd-<N>-` change 時，之後的 `idd-implement` 照契約第 3 步停下，不 propose、不 apply，要人重跑 `/idd-plan`；沒有開著的 change 時（中止之後通常如此）這一行不擋任何 run，之後的 `idd-implement` 照它的 Step 0.6 重新決定，可能直接 propose、apply（要不要擋住未核准的 plan 在 #496）。**type=meeting 改說**「Meeting Plan 中止：{reason}；調整議程後重跑 `/idd-plan #NNN`，或直接 `/idd-close #NNN`（close gate 退回 Diagnosis 的 Phase C）」——meeting 沒有 Complexity 可調（#383 verify r2） |

### Step 6: Chain to /idd-implement

> **`type=meeting` → 跳過本步（skip-chain，#57）**：判斷依據同 Step 2，是 Step 1 gate 的 `TYPE=meeting`，不重新從 label 或本文解析（#383 verify r5）。meeting 是 user-driven deliberation，不是 TDD loop。`type=meeting` 的 plan 用 **meeting-adapted Plan body** schema（Phase A/B/C 審議計畫：議程 → 決策點 → 行動項，非 code-centric 的 Files & Changes），且 **不 chain 到 /idd-implement**（輸出不含對 `/idd-implement` 的邀請 / 呼叫）。plan 過 user approve 後即結束於 deliberation artifact；closing 走 decision→action mapping、無 `/idd-verify` TDD pass（見 idd-close）。以下 chain 僅適用於 code-centric（bug / feature / refactor）plan。

User approved → invoke idd-implement skill 繼續 TDD loop：

```
Skill(skill="issue-driven-dev:idd-implement", args="#NNN")                          # 不寫規格時
Skill(skill="issue-driven-dev:idd-implement", args="#NNN --spec-change <名稱>")     # 要寫規格時（#480）
```

本 skill 是帶 `--cwd` 被呼叫的話（#389），兩種寫法的 args 都再加上 `--cwd $CWD`（例：`args="#NNN --cwd $CWD"`），讓 idd-implement 在同一個 local clone 上建 branch 與 commit；不帶的話它會落在 session cwd。本 skill 的 args 帶 `--pr --pr-by-caller`（`/idd-all` 的 PR path，#416）時也原樣轉給 idd-implement：PR 由 idd-all 在 verify 之後開，idd-implement 不先開一個。

idd-implement 會偵測到 issue 已有 `## Implementation Plan` comment（Step 2 post 的），不另貼 plan：要寫規格時在它的 Step 2 用核准的名稱以輕量形式 propose，propose 完把 change 的 tasks 另貼成一則 `## Spec tasks (change <名稱>)` 留言，這則核准過的 Implementation Plan 一個字都不改（#499）；有 change 時 Step 2.5 只略過 TaskList（進度記在 `tasks.md`）；不寫規格時照舊在 Step 2.5 bootstrap TaskList。之後進 Step 3 TDD loop。

要寫規格時（#480），args 帶上核准的 plan 行的 change 名稱（`#NNN --spec-change <名稱>` 寫在 args 的文字裡即可），idd-implement 用這個名稱以輕量形式 propose，再 apply 與 Step 4.5 收尾，與 Simple tier 相同，只差 tasks 的去處（另貼留言，不改這則 plan）；change 已經開著（上次中斷）就直接用它。

> **為什麼 chain 而不是把 idd-implement 的內容 inline？** 保持 single source of truth — idd-implement 的 TDD discipline / scope guard / commit conventions / PR flow 全部由 idd-implement 定義，idd-plan 只在前面加 approval gate。Inline 會 drift。

### Step 7: Auto-Update Issue Body

idd-implement 結束後，已自帶 idd-update 同步（phase → `implemented`）。但 idd-plan 自己也要在 Step 4 之後立刻跑一次 idd-update（phase → `planning`）標記「已 enter plan mode」這個中間狀態：

```
Skill(skill="issue-driven-dev:idd-update", args="#NNN")
```

phase 流程：`diagnosed` → (idd-plan Step 4 completed) `planning` → (idd-implement done) `implemented` → (verify) `verified` → (close) `closed`

## 鐵律

- **不跳過 EnterPlanMode**。AskUserQuestion 是不夠的 — 它只是 yes/no 確認，agent 仍有「忘了就動手」的可能。`EnterPlanMode` 用 runtime constraint 強制 read-only。
- **Implementation Plan 必須先 post 到 issue 才 enter plan mode**。Plan mode 期間不能 post，沒先 post 就沒 audit trail。
- **不在 plan mode 期間呼叫 stateful tools**。Runtime 會 reject，但更重要的是 design intent — plan mode 是 deliberation moment，不是 execution moment。
- **Aborted 不直接 close issue**。User 可能只是「現在不想做」，不是「永遠不做」。phase 留在 `diagnosed`，不改成 `closed`，也不改成 `needs-fix`（那是 verify 沒過，#500），留 escape hatch。
- **Revise 用 PATCH 更新原 comment 而非新 comment**。多個 plan 版本散在 issue timeline 會干擾 idd-close 的 checklist gate（gate 只看最後一個 `## Implementation Plan`，但 user 看 issue 會困惑哪個是 final）。

## Auto-Update

- Step 4 completed → `idd-update` phase → `planning`
- 整個 idd-plan 結束（含 chain to idd-implement 完成）→ idd-implement 自帶的 auto-update 把 phase 推到 `implemented`

## Next Step

idd-plan 結束 = idd-implement 結束。所以 next step 沿用 idd-implement 的 next step：

```
/issue-driven-dev:idd-verify #NNN
```

**type=meeting 例外（#383）**：Meeting Plan 不 chain 到 idd-implement，也沒有 TDD verify。next step 是做完 Phase C 的行動項之後：

```
/issue-driven-dev:idd-close #NNN
```

## 與 idd-implement 的關係

idd-plan 不取代 idd-implement，它是 idd-implement 的 superset：

```
idd-plan #NNN
  ├─ Step 1-3: read + draft + post Implementation Plan
  ├─ Step 4: EnterPlanMode → user reviews → ExitPlanMode (approve / revise / abort)
  └─ Step 6: → idd-implement #NNN
              ├─ Step 0-1: bootstrap + read (re-read same issue, plan already posted)
              ├─ Step 2: no new plan (existing plan detected); with --spec-change, propose the light change and post its tasks as a separate comment (#480, #499)
              ├─ Step 2.5: bootstrap TaskList (skipped when there is a change; progress lives in tasks.md)
              ├─ Step 3: TDD loop
              ├─ Step 4: scope guard
              ├─ Step 5: checklist sync + Implementation Complete comment
              └─ Step 5.5: PR (if PR path) / Step 6: idd-update phase=implemented
```

idd-implement 偵測到 issue 上最新的 plan 是本 skill 貼、人核准過的那一則（`spec-change.py plan` 印 `"approved_plan": true`，#500）就不另貼 plan，避免 plan duplication；要寫規格時的 propose 仍在它的 Step 2 做。

## 與 idd-all 的整合

`idd-all` Phase 3 的 routing **依 interaction 軸分流**，Plan tier 的兩種模式走不同路（#292 之後）。normative source 是 [`idd-all/SKILL.md`](../idd-all/SKILL.md) 的 dispatch table；本表與它衝突時以它為準：

| Complexity | attended | unattended |
|---|---|---|
| `Simple` | Phase 3a：`/idd-implement` | Phase 3a：`/idd-implement` |
| `Plan` | **Phase 3p：`/idd-plan`** —— 本 skill 的 `EnterPlanMode` 閘門照常 fire，approve 後由本 skill chain 到 `/idd-implement` | Phase 3a：`/idd-implement` 直送，final report 標記 `[Plan tier deliberation skipped under unattended mode]` |
| `Spectra` | Phase 3b：`spectra-discuss → propose → apply` | 同左 |

**降級只發生在 unattended。** Plan tier 的價值是 user approval：unattended 沒有 user 在鍵盤前，閘門無從等待，所以那條路徑是**刻意**的降級、而且必須在報告裡講出來。attended 相反 —— 把 plan 呈現給 user 正是 attended 模式存在的理由之一。

> **本段曾經是一句全稱句**（#317）：「**idd-all 不該走 Plan path**…應該 fallback 走 Simple path」。它的 unattended 半段是對的，錯在把一個分支的結論寫成無條件的 —— 而 #292 之後，attended `idd-all` 走的正是 `/idd-plan`。以本檔為準的讀者會得到與實際行為相反的結論。**能列舉的就列舉**：兩種模式各佔一格，不要先寫一句總括再補例外。

**type=meeting 先於上表任何一列**（#383）：attended → Phase 3m：本 skill 寫 `## Meeting Plan`，skip-chain，不接 `/idd-implement`；unattended → 停在 `diagnosed`，不跑本 skill，Action item 指向 `/idd-plan` 或 `/idd-close`。以 idd-all 的 dispatch table 為準。
