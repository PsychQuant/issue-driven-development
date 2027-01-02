---
name: idd-clarify
user-invocable: false
description: |
  Scan an existing GitHub issue body for terminology / ambiguity / missing-context gaps and annotate via surfacing-only `### Clarity Surface` block.
  Standalone primitive — also delegated by `idd-issue` Step 4.6, gated by `idd-diagnose` Step 0.5.
  Use when: issue 已經存在但讀起來含糊 —— 術語沒定義、指涉不明、前提缺失，想在往下走之前先把不清楚的地方標出來讓人補。
  防止的失敗：帶著沒對齊的假設一路做到底，交付後才發現雙方講的根本不是同一件事。
---

# /idd-clarify — 語意校正 surface

> **Cloud session（#416）**：在 Claude Code 雲端 session（`CLAUDE_CODE_REMOTE=true`）裡，GitHub GraphQL 被封鎖：本 skill 的 `gh issue|pr|label|repo` porcelain 與 `gh auth status` 依 [`references/claude-code-remote-tools.md`](../../references/claude-code-remote-tools.md) 改走 REST（讀取用 `scripts/lib/gh-rest.sh`，issue 寫入仍經 `scripts/gh-egress.sh`）。

第三條 IDD quality axis(terminology / semantic accuracy)的執行者。**不替 user resolve**,只在 issue body annotate 疑點讓 downstream 看到。

## 核心原則

> Surface-only。AI 不是 oracle,user 也不一定是 oracle。Clarity Surface 把 doubt 放到 audit trail,讓 future reader / 自動化 chain 都看得到。

有人在場時，掃描之後會用選項框問還沒回答的列（Step 6.5，#422）。回答的是使用者，本 skill 只負責問與記，不替人選。

## Skill graph 三軸位置

| Axis | Existing safeguard | Skill |
|---|---|---|
| Confidence(客戶是否真的反映)| IC_R010 | `idd-issue` Step 4.4 + `idd-diagnose` Step 3.4 |
| Verbatim(原文是否被改寫)| IC_R007 | `idd-issue` Step 1 source preservation |
| **Terminology / Semantic accuracy** | **無** | **本 skill `idd-clarify`** |

## Composability

```
/idd-clarify <#N>                  ← standalone primitive(retroactive 對既存 issue)
    ↑ delegated by
idd-issue (Step 4.6 auto-invoke)   ← orchestrator(zero UX burden)
    ↑ gated by
idd-diagnose (Step 0.5 PR Gate)    ← 有人在場先問；還有 unresolved rows 就 refuse 進 diagnose
```

## Configuration

按 [config-protocol](../../references/config-protocol.md) 解析 target repo:

- `--repo owner/repo` flag → per-invocation override；cwd 不必是 git repo，沒有寫入權時只顯示、不寫入（#363）
- Walk-up `.claude/issue-driven-dev.local.json`(`scripts/find-idd-config.sh`:只找 cwd 所在 repo 自己的設定)
- Path / git predicates 自動匹配

**Group/predicate 行為**:本 skill 操作既存 issue,只用 path/git 類 predicate。Group config 會 fall through 到 primary repo。

## 參數

```
/idd-clarify #42                          → 對 #42 scan + annotate，有人在場時接著問(default invocation)
/idd-clarify #42 --status resolved=2,reason → update row 2 → resolved
/idd-clarify #42 --status dismissed=3,reason → update row 3 → dismissed
/idd-clarify #42 --status resolved=2,reason --status dismissed=3,reason → 兩列一次寫回
/idd-clarify #42 --cwd /path/to/clone     → cross-repo invocation(per references/cross-repo-cwd.md)
```

`--status` update mode `(category: state-field-update, scope: "### Clarity Surface" row status field)` — 修改 named row 的 status enum field(resolved / dismissed),row 內 prose 不動。 依 [`rules/append-vs-modify.md`](../../rules/append-vs-modify.md)。

`--status` 是給腳本與非互動用的介面，不問問題。可以帶多個，一次寫回；其中一個不對就全部不寫（#422）。列號從 1 起算，正文裡有第二個 `### Clarity Surface` 區塊（掃描過兩次）時接著往下數。

## Cross-repo invocation

支援 `--cwd /path/to/local/clone` flag,語意同 `idd-diagnose` / `idd-verify`。Step 0 解析 `--cwd` 後,後續所有 `git`/`gh` 命令依 [`references/cross-repo-cwd.md`](../../references/cross-repo-cwd.md) substitution rule 改寫。

## Execution

### Step 0: Bootstrap Stage Task List(強制)

**在動任何事之前**用 `TaskCreate` 建 stage-level task list:

```
TaskCreate(name="parse_args", description="Step 1: 解析 #N + 可選 --status flag + --cwd flag")
TaskCreate(name="resolve_target", description="Step 2: target repo 解析(per config-protocol)")
TaskCreate(name="read_issue_body", description="Step 3: gh issue view #N 讀 body")
TaskCreate(name="dispatch_by_mode", description="Step 4: 依 args 走 scan mode(無 --status)或 update mode(有 --status)")
TaskCreate(name="scan_or_update", description="Step 5: scan mode → 三類 detect + compose;update mode → 組出新正文")
TaskCreate(name="privacy_scrub_gate", description="每次寫到 GitHub 之前：依 rules/privacy-scrubbing.md 解析 $SCRUB_LEVEL、對全文做語意自審，一律經 gh-egress.sh --scrub-attested 送出")
TaskCreate(name="patch_body", description="Step 6: 經 gh-egress.sh edit 寫回 annotated body；被拒就停，正文不變")
TaskCreate(name="ask_rows", description="Step 6.5（#422，只有 scan mode）: 有人在場時，用 AskUserQuestion 問還沒回答的列（每列一題、每輪最多 4 題、每題都有「稍後」），依 references/clarity-questions.md 一次寫回；無人值守時不問")
TaskCreate(name="report_and_stop", description="Step 7: echo summary(N rows surfaced 或 row X marked Y)")
```

完成每一步立即 `TaskUpdate → completed`。**靜默完成 = 違規**。

### Step 1: Parse args

```bash
# >>> arg-parse
# #656, #437: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 64; }
NUMBER=""           # 必要,gh issue number
STATUS_ARGS=()      # every --status, as Step 5b passes them on (#422); the three below hold the last one
STATUS_ACTION=""    # "" | "resolved" | "dismissed"
STATUS_ROW_IDX=""
STATUS_REASON=""
CWD_FLAG=""
REPO_FLAG=""        # --repo: the repository of the issue (#363)

# Parse positional + flags
# #598: a shift loop, not `for ((i=0; i<${#ARGS[@]}; i++))` — zsh arrays start at 1, so an index loop from 0
# never reads the last argument under zsh (the shell of Claude Code's Bash tool).
while [ $# -gt 0 ]; do
  arg=${1}; shift
  case "$arg" in
    "#"*) NUMBER="${arg#\#}" ;;
    --status)
      STATUS_RAW="${1:-}"; [ $# -gt 0 ] && shift
      STATUS_ARGS+=(--status "$STATUS_RAW")
      # Parse "resolved=2,reason text" or "dismissed=3"
      STATUS_ACTION="${STATUS_RAW%%=*}"
      STATUS_TAIL="${STATUS_RAW#*=}"
      STATUS_ROW_IDX="${STATUS_TAIL%%,*}"
      STATUS_REASON="${STATUS_TAIL#*,}"
      [ "$STATUS_REASON" = "$STATUS_TAIL" ] && STATUS_REASON=""  # no comma → no reason
      ;;
    --cwd) CWD_FLAG="${1:-}"; [ $# -gt 0 ] && shift ;;
    --cwd=*) CWD_FLAG="${arg#--cwd=}" ;;
    --repo) REPO_FLAG="${1:-}"; [ -n "$REPO_FLAG" ] || abort "--repo needs OWNER/REPO"; shift ;;
    --repo=*) REPO_FLAG="${arg#--repo=}"; [ -n "$REPO_FLAG" ] || abort "--repo needs OWNER/REPO" ;;
  esac
done

# Validate
[ -z "$NUMBER" ] && abort "Missing issue number. Usage: /idd-clarify #N [--status action=row[,reason]]"
[[ ! "$NUMBER" =~ ^[0-9]+$ ]] && abort "Invalid issue number: $NUMBER"
# <<< arg-parse
```

### Step 2: Resolve target

Per [config-protocol](../../references/config-protocol.md):

```bash
# #656, #437: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }
if [ -n "${REPO_FLAG:-}" ]; then
  # #363: --repo is the repository of the issue; the current directory is not asked.
  GITHUB_REPO=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" name --repo "$REPO_FLAG") \
    || abort "--repo '$REPO_FLAG' is not OWNER/REPO"
else
CWD="${CWD_FLAG:-$PWD}"
[ -d "$CWD" ] || abort "--cwd path '$CWD' does not exist"
git -C "$CWD" rev-parse --git-dir > /dev/null 2>&1 || abort "$CWD is not a git repo"

# The configured github_repo of this repository, else its origin (config-protocol mechanisms 4 and 5, #830)
GITHUB_REPO=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/find-idd-config.sh" repo --cwd "$CWD") \
  || abort "Could not resolve target repo. Pass --repo owner/repo or set github_repo in this repository's IDD configuration."
fi
```

### Step 3: Read issue body

```bash
# #656, #437: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }
BODY=$(gh issue view "$NUMBER" --repo "$GITHUB_REPO" --json body --jq '.body') \
  || abort "Cannot read issue #$NUMBER from $GITHUB_REPO (gh's message is above)"   # stderr 不混進正文：Step 6 會把它寫回
```

### Step 4: Dispatch by mode

```
if [ ${#STATUS_ARGS[@]} -eq 0 ]; then    # 沒有帶 --status；帶了但沒有值的由 Step 5b 拒絕
  → Step 5a (scan mode)
else
  → Step 5b (update mode)
fi
```

### Step 4.8.A: Unattended mode detection (v2.74.0+, #137)

Step 5a (scan mode) 開始前,偵測 unattended mode。 若 unattended → 寫的 surfaced rows 全部用 `deferred` status + cite-registered reason literal,而非 `surfaced`。 Step 0.5 gate 對 reason-matched `deferred` rows proceed-with-warn,unattended chain 不再 silent break。

**Detection（#123/#222 — 經 unattended-contract 統一，TTY heuristic 移除）**:

```bash
# TTY check 在 harness 內恆真（#222）— 不得用。唯一可靠訊號 = state file + env var
# （contract 見 references/unattended-contract.md）。
DIRECTIVE='<yes|no>'   # whether the args hold the UNATTENDED MODE directive
case "$DIRECTIVE" in yes|no) ;; *) echo "Step 4.8.A: DIRECTIVE was not filled in: yes or no" >&2; exit 1 ;; esac
. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/unattended-state.sh"
IS_UNATTENDED="false"
# in a run with a question list the rows are asked (Step 6.5), so they start as surfaced (#918)
if idd_in_run "$DIRECTIVE" "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"; then :
elif [ $? = 3 ]; then exit 3   # a list is open and the directive is missing: the lines above say what to do
elif is_unattended "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"; then
  IS_UNATTENDED="true"
fi
```

結束碼 3：這個 session 有一份還沒結束的問題清單，而 args 沒有 directive（#918）。什麼都不問，照它印的做，再跑同一個區塊。

**Reason literal**:cite [`rules/append-vs-modify.md` § Reason pattern registry](../../rules/append-vs-modify.md#reason-pattern-registry) — literal `unattended-auto-Step-4.6-deferred` 是 **single source of truth**;本 SKILL.md **不**內嵌字面拷貝。 Implementation 讀 registry table row corresponding to「originating action: `/idd-clarify` Step 4.8.A」。

**Behavior dispatch**:

| Mode | Action |
|------|--------|
| Attended (`IS_UNATTENDED=false`) | proceed to Step 5a normal — emit `surfaced` rows；寫回之後 Step 6.5 用 `AskUserQuestion` 問 |
| Unattended (`IS_UNATTENDED=true`) | Step 5a emits rows with `status=deferred` + `reason=<registry-cited literal>` instead of `surfaced` (see Step 5a unattended variant below) |

`(category: state-field-update, scope: "### Clarity Surface" row status field — extended for unattended branch per #137)` per [`rules/append-vs-modify.md`](../../rules/append-vs-modify.md)。

### Step 5a: Scan mode — three-class detect

**Library load**:每次 invocation **fresh read**,no cache(per spec `openspec/specs/idd-clarify/spec.md` scenario):

```bash
# #656, #437: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }
LIBRARY_FILE="${CLAUDE_PLUGIN_ROOT}/references/terminology-canonical.md"
[ -f "$LIBRARY_FILE" ] || abort "Terminology library missing: $LIBRARY_FILE"
LIBRARY_CONTENT=$(cat "$LIBRARY_FILE")
```

**IC_R007 verbatim preservation guard**:

- **不** 修改 source blockquote(以 `>` 開頭的 line)— 只 annotate 在 body 末段加新 section
- **不** 修改任何既存 `### ` heading 內容

**Three-class scan**:

1. **Terminology** — body 內 domain term 對照 library row 的 "source term" + "context" pattern。Match → 預期 row:
   ```
   | terminology | "<quoted body excerpt>" | <library suggested_canonical> | surfaced |
   ```

2. **Ambiguity** — body 內 phrase 有 multiple plausible interpretations 且 critical variable under-specified。Heuristic:
   - "我們的 X / your X" 沒指明 X
   - "做 K-means" 沒指明 k value 範圍
   - Acronym 沒 expand 過(`API`/`MLM`/`PCA` 等)
   - Conflicting modifier(「快速但精確」)
   
   Match → 預期 row:
   ```
   | ambiguity | "<quoted body excerpt>" | <detected-interpretation candidates 列表> | surfaced |
   ```

3. **Missing-context** — body 描述 analysis / implementation 需要 input X 但 source 未指定。Heuristic:
   - "分析需要 customer data" 但無 customer table 來源
   - "join with sales" 但無 sales table 來源 / schema
   - "用 review 評分" 但無 review 評分 prompt / pipeline 規格
   
   Match → 預期 row:
   ```
   | missing-context | "<quoted body excerpt>" | <gap description: '<X> 來源未指定'> | surfaced |
   ```

**Compose `### Clarity Surface` block**:

```markdown
### Clarity Surface(idd-clarify run <ISO 8601 timestamp>)

| Type | Source | Question for you | Status |
|---|---|---|---|
| terminology | "..." | ... | surfaced |
| ambiguity | "..." | ... | surfaced |
| missing-context | "..." | ... | surfaced |
```

**第三欄寫「問句」，不是分析（#294）**：使用者原話 ——

> 「iddclarify我覺得你可以直接放對使用者的問題」

那一欄的讀者是**要做裁決的人**。寫成描述式分析（「此處 X 與 Y 的界線未定義」），他讀完還得自己把分析還原成一個可回答的問題，才知道要決定什麼。直接寫成問句，讀完就能回答：

| ❌ 描述式 | ✅ 問句 |
|---|---|
| 「`phase` 與 `status` 在本文中混用，語義邊界未定義」 | 「`phase` 和 `status` 是同一件事嗎？如果不是，哪一個是給人看的？」 |
| 「未指明此規則套用於既有 repo 或僅新建 repo」 | 「這條規則要不要回頭套用到已經存在的 32 個 repo？」 |
| 「缺少失敗時的預期行為」 | 「如果它失敗了，你希望它擋下來、還是印個警告繼續？」 |

問句要**可以用一句話回答**。若一個疑點需要三個問題才問得完，那是三個 row，不是一個 row 塞三句。

**Empty surface case**:no detection → 仍 emit:

```markdown
### Clarity Surface(idd-clarify run <ISO 8601 timestamp>)

| Type | Source | Question for you | Status |
|---|---|---|---|
| (none) | — | no issues detected | passed |
```

**Why emit empty marker**:避免 `Step 0.5` gate 把「沒跑過 clarify」跟「跑過、通過」混淆。passed row 是顯式 declaration。

**Unattended variant (v2.74.0+, #137)** — when Step 4.8.A detected `IS_UNATTENDED=true`,every detected surfaced row is written with `status=deferred` + `reason=unattended-auto-Step-4.6-deferred` (cited from rules/append-vs-modify.md § Reason pattern registry) **instead of** `surfaced`。 Schema extends to 5-column table:

```markdown
### Clarity Surface(idd-clarify run <ISO 8601 timestamp>, unattended)

| Type | Source | Question for you | Status | Reason |
|---|---|---|---|---|
| terminology | "..." | ... | deferred | unattended-auto-Step-4.6-deferred |
| ambiguity | "..." | ... | deferred | unattended-auto-Step-4.6-deferred |
```

Attended-mode schema unchanged (4-column, no Reason). `/idd-diagnose` Step 0.5 gate handles both schemas — backward compatible。 Reason column absent → treated as legacy/manual `deferred` row(REFUSE behavior preserved per `rules/append-vs-modify.md` Backward-compat fallback section)。

**寫入之前檢查這個區塊（#343）**：把組好的區塊（只有新的這一個，不是整份正文）放進 `$CLARITY_BLOCK`，在同一次 Bash 呼叫裡跑下面這一段。`Type` 只能是 `terminology`、`ambiguity`、`missing-context`、`(none)`，`Status` 只能是 `surfaced`、`deferred`、`resolved`、`dismissed`、`passed`，逐字照寫，不加粗、不加後綴。它列出不合的列時照著改再跑，過了才到 Step 6；找到的疑點不屬於這三類時歸到最接近的一類，差別寫在問句裡。

```bash
printf '%s\n' "$CLARITY_BLOCK" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/clarity-gate.py" --check-block && echo "→ clarity block: ok"
```

### Step 5b: Update mode — row status mutation

```bash
# #656, #437: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }
# 讀 --status、找列、換 Status 那一格、組出整份新正文都在 helper（#422、#343、#322、#802）：其他位元組不動，不經過 echo。
# stderr 一列印一行 `row N status: <新的值>`（Step 7 用）；action 不是 resolved／dismissed 或列號不是數字結束碼 2，
# 找不到區塊 3，列號不存在 4 並列出合法的列號。任何一個不對，全部不寫。
NEW_BODY=$(printf '%s' "$BODY" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/clarity-rows.py" apply "${STATUS_ARGS[@]}") \
  || abort "the Clarity Surface of #$NUMBER was not updated (the reason is above); the body is unchanged"
```

### Step 6: PATCH body via gh-egress.sh edit

`$NEW_BODY` 不跨 Bash 呼叫，所以 Step 3 的讀取、組 `$NEW_BODY` 與下面的寫回放在同一次呼叫。update mode 由 Step 5b 組好，Step 1 的解析（`STATUS_ARGS`）也在同一次呼叫裡：少了它，helper 以 2 結束、什麼都不寫；scan mode 用 `NEW_BODY="$BODY"$'\n\n'"$CLARITY_BLOCK"`（`$CLARITY_BLOCK` 是 Step 5a 的區塊，以單引號 heredoc 設定）。正文不經過 `echo`：zsh 的 `echo` 會解讀反斜線（#802）。

```bash
# #656, #437: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }
# （#427）經 gh-egress.sh 寫回；$SCRUB_LEVEL 依 rules/privacy-scrubbing.md 解析，與這一行同一次工具呼叫。
# 後面不接管線：管線的結束碼是最後一個指令的，wrapper 的拒絕會被當成成功。
# #363: no write access → shown here only, not written, not stored (references/third-party-target.md).
CLARITY_ACCESS=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" access --repo "$GITHUB_REPO") || CLARITY_ACCESS=third-party
if [ "$CLARITY_ACCESS" != write ]; then
  printf '%s\n' "$NEW_BODY" | awk '/^### Clarity Surface/{f=1; print; next} f && /^(#|##|###) /{f=0} f'
  echo "ℹ 對 $GITHUB_REPO 沒有寫入權：Clarity Surface 只顯示在上面，不寫進 #$NUMBER 的正文，也不存檔。"
  exit 0
fi
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$NUMBER" --repo "$GITHUB_REPO" --body "$NEW_BODY" --scrub-attested "$SCRUB_LEVEL" \
  || abort "gh-egress.sh edit 結束碼 $?：正文沒有變更（見 Failure modes）"
```

### Step 6.5: 有人在場時，問還沒回答的列（#422，只有 scan mode）

Step 6 寫回之後跑下面這一段。沒有寫入權時它不問：答案沒有地方寫。`--status`（update mode）不跑本步。呼叫者帶了 `UNATTENDED MODE` directive、而沒有進行中的 `/idd-all` run 時也不跑。

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'; CWD='<CWD>'; DIRECTIVE='<yes|no>'   # 區塊自己帶值（#414），保留單引號；CWD 是 `--cwd` 的資料夾，沒有帶就是目前的資料夾，寫絕對路徑；DIRECTIVE：args 帶 UNATTENDED MODE directive 寫 yes，沒有寫 no
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" dir="$CWD" || exit 1
case "$DIRECTIVE" in yes|no) ;; *) echo "Step 6.5: DIRECTIVE was not filled in: yes or no" >&2; exit 1 ;; esac
if ! . "${CLAUDE_PLUGIN_ROOT}/scripts/lib/unattended-state.sh" || ! type is_unattended_for idd_in_run >/dev/null 2>&1; then
  echo "→ Step 6.5: cannot tell whether a person is here, no row is asked"; exit 0
fi
# A run with a question list asks too: it prints the rows and waits once (#918)
if idd_in_run "$DIRECTIVE" "$CWD"; then :
elif [ $? = 3 ]; then exit 3   # a list is open and the directive is missing: the lines above say what to do
else
  if [ "$DIRECTIVE" = yes ] || is_unattended_for "$CWD"; then echo "→ Step 6.5: unattended, no row is asked"; exit 0; fi
fi
if [ "$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" access --repo "$GITHUB_REPO")" != write ]; then
  echo "→ Step 6.5: no write access to $GITHUB_REPO, no row is asked"; exit 0
fi
BODY=$(gh api "repos/$GITHUB_REPO/issues/$NUMBER" --jq '.body // ""') \
  || { echo "✗ Step 6.5: could not read issue #$NUMBER — no row was asked" >&2; exit 1; }
printf '%s' "$BODY" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/clarity-rows.py" list --issue "$NUMBER"
```

結束碼 0：沒有要問的列，或這裡不能問（印出原因），到 Step 7。結束碼 1：沒有問任何一列，因為讀不到正文、區塊的值沒有填好，或還沒解決的列沒有 Status 格可以寫答案（印出閘門的拒絕）；到 Step 7，把印出的原因寫進報告。結束碼 3：這個 session 有一份還沒結束的問題清單，而 args 沒有 directive（#918）。什麼都不問，照它印的做，再跑同一個區塊。結束碼 10：**現在就問**，照 [`references/clarity-questions.md`](../../references/clarity-questions.md) 用 `AskUserQuestion`，每列一題、每輪最多 4 題、每題都有「稍後」；不把列抄成散文請使用者打字，也不改印 `--status` 指令。由進行中的 `/idd-all` run 呼叫（args 帶 directive，而且 `run-questions.py active` 以 0 結束）時不開選項框，改照 [`references/clarity-questions.md`](../../references/clarity-questions.md)〈`/idd-all` 的 run 裡〉印出每一列、往下等一次；時限到了沒有人回答的列記 `defer`。答案寫進答案檔之後跑下面這一段，一次寫回：

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'; ANSWERS='<FILE>'; SCRUB_LEVEL='<SCRUB>'   # 區塊自己帶值（#414）；等級依 rules/privacy-scrubbing.md
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" file="$ANSWERS" scrub="$SCRUB_LEVEL" || exit 1
abort() { printf 'ABORT: %s; the answers are still in %s\n' "${1}" "$ANSWERS" >&2; exit 1; }
BODY=$(gh api "repos/$GITHUB_REPO/issues/$NUMBER" --jq '.body // ""') || abort "could not read issue #$NUMBER"
NEW_BODY=$(printf '%s' "$BODY" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/clarity-rows.py" apply --answers "$ANSWERS") || abort "no answer was written"
if [ "$NEW_BODY" != "$BODY" ]; then   # 全部選「稍後」時沒有東西要寫
  [ "$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" access --repo "$GITHUB_REPO")" = write ] || abort "no write access to $GITHUB_REPO"
  # 正文原本就有的 @login 已經發布過，再寫一次不會多通知人；答案新加的不列進去，照樣被擋
  OLD=$(mktemp) || abort "no temporary file"
  printf '%s' "$BODY" > "$OLD"; KNOWN=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-edit-helper.py" existing-mentions "$OLD"); rm -f "$OLD"
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$NUMBER" --repo "$GITHUB_REPO" --body "$NEW_BODY" --scrub-attested "$SCRUB_LEVEL" ${KNOWN:+--mention-attested="$KNOWN"} \
    || abort "gh-egress.sh edit did not write them (exit $?, see above and Failure modes)"
fi
printf '%s\n' "$NEW_BODY" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/clarity-gate.py" --issue "$NUMBER" 2>/dev/null || true   # 只為了 Step 7 的報告：還剩幾列
```

寫回被拒、訊息是 `exit 11` 時，擋下的是答案裡的 `@login`（正文原本就有的不擋）：照 [`references/clarity-questions.md`](../../references/clarity-questions.md)〈怎麼記〉改答案檔，重跑同一個區塊。

選「稍後」的列維持未回答，`/idd-diagnose` 照樣擋。掃描的區塊在 Step 6 已經寫好，所以本步沒有問成、沒有人回答、或答案沒有寫回，都**不是** `/idd-clarify` 失敗：在 Step 7 的報告寫明，`/idd-issue` 不因此加 deferred placeholder。

### Step 7: Report and stop

**Scan mode**:
```
✓ /idd-clarify #N complete
  Rows surfaced: <count>
  Answered now: <count>；still unanswered: <count> (稍後、沒有問成或無人值守)
  Empty marker: <yes/no>
  Block location: end of issue body

Next (only when a row is still unanswered):
  - /idd-diagnose #$NUMBER asks them again before it starts, and refuses while one is unanswered
  - From a script: /idd-clarify #$NUMBER --status resolved=<idx>,<reason> (or dismissed=<idx>,<reason>; may be repeated)
```

**Update mode**:
```
✓ /idd-clarify #N: <count> row(s) updated
  row <idx> status: <new status>      (one line for each row, as Step 5b printed it)
  Block updated in issue body

Next:
  - View: gh issue view #$NUMBER -R $GITHUB_REPO
  - If all surfaced rows resolved/dismissed, /idd-diagnose #$NUMBER will no longer refuse
```

## Failure modes

| Situation | Behavior |
|---|---|
| Issue doesn't exist | abort with `gh issue view #N` exit code passthrough |
| Library file missing | abort with explicit path; suggest reinstall plugin |
| Empty `--status` reason | warning but proceed(reason 是 SHOULD,不是 SHALL)|
| `--status` row index out-of-range | abort with valid indices listed |
| `--status` action invalid | abort with `resolved|dismissed` 二選一錯誤 |
| 帶多個 `--status`，其中一個不對 | abort，全部不寫 |
| Step 6.5 的答案對不上列（`clarity-rows.py apply` 結束碼 5：列出之後正文被改過） | 什麼都沒有寫，答案檔還在；重跑 `list` 再對一次（`references/clarity-questions.md`） |
| Step 6.5 寫回答案時 `gh-egress.sh edit` 以 11 結束 | 什麼都沒有寫，答案檔還在。擋下的是答案裡的 `@login`，正文原本就有的已經帶在 `--mention-attested`；把答案檔裡那個 `@` 拿掉再重跑（`references/clarity-questions.md`） |
| `gh-egress.sh edit` 結束碼不是 0 | abort，正文未變更。10：整份正文（含別人寫的部分）有家目錄的絕對路徑；11：有未確認的 `@login`；13：`$SCRUB_LEVEL` 沒有解析；15：`$NEW_BODY` 是空的（跨工具呼叫遺失）；低於 10：gh 自己失敗。修掉原因後重跑 |
| Already-resolved row + same action | idempotent — overwrite reason / no-op,exit 0 |
| Race condition(body 改變)| acceptable — last-write-wins（edit 是整份覆寫）|

## Behavior contracts

詳細 normative requirements 見 [`openspec/specs/idd-clarify/spec.md`](../../../../openspec/specs/idd-clarify/spec.md)。

主要的 capability requirements:
1. Standalone primitive surfacing(scan mode)
2. Status resolution interface(update mode)
3. Operates on existing issues only
4. Terminology library reload per invocation
5. 有人在場時問還沒回答的列，一次寫回（Step 6.5，#422）

## 鐵律

- **Surface-only**:不替 user 找答案,不 PATCH 既存 blockquote。
- **Library fresh-read every invocation**:無 cache,user 改 library 立即生效。
- **Audit trail forever**:`--status` 更新 row,**不**刪 row(歷史保留)。
- **Empty surface 仍 emit passed marker**:`Step 0.5` gate 需區分「沒跑」跟「跑過通過」。
- **IC_R007 verbatim preservation**:不動 source blockquote,annotation 加在 body 末段。

## Examples

### Example 1: scan mode against #804(K-means 特徵值 case)

```bash
/idd-clarify #804
```

Expected output:
```
✓ /idd-clarify #804 complete
  Rows surfaced: 2
  Answered now: 0；still unanswered: 2
  Empty marker: no

Annotation appended:

### Clarity Surface(idd-clarify run 2026-05-22T03:42:18Z)

| Type | Source | Question for you | Status |
|---|---|---|---|
| terminology | "可否 prompt 跟他說各群要有至少一個最高得分的特徵值" | 這裡的「特徵值」指的是分群變數（distinguishing variable）嗎？ | surfaced |
| missing-context | "請根據上面網址的Ｋ欄的情感、人、場..." | customer × attribute 的分數要從哪裡讀？那份 GSheet 看起來只有 metadata。 | surfaced |
```

### Example 2: dismiss a false positive

```bash
/idd-clarify #804 --status dismissed=1,客戶確認特徵值在這 context 是 eigenvalue 意義
```

Output:
```
✓ /idd-clarify #804: 1 row(s) updated
  row 1 status: dismissed @ 2026-05-22T03:48:12Z (reason: 客戶確認特徵值在這 context 是 eigenvalue 意義)
```

### Example 3: resolved after domain expert clarification

```bash
/idd-clarify #804 --status resolved=2,老師確認從 review AI 評分產生 df_qef_customer_attributes
```

### Example 4: dismissed → resolved transition

```bash
# Step 1: dismissed earlier
/idd-clarify #100 --status dismissed=3,看似 misuse 其實正確

# Step 2: 後來 domain expert push back
/idd-clarify #100 --status resolved=3,確認是 misuse,改用 canonical
```

After step 2 the row status:
```
| ... | resolved (was: dismissed @ 2026-05-21T22:18:33Z; reason: 確認是 misuse, 改用 canonical) |
```

Original dismissal timestamp preserved per audit-trail rule。

## Next Step

依使用 mode 而異:

- 跑完 scan mode → 有人在場時 Step 6.5 已經問過；選「稍後」的列由 `/idd-diagnose #N` 再問，或用 `--status` 處理
- 跑完 update mode → 確認後 `/idd-diagnose #N` 進 routing(若全 resolve/dismiss)
- 對 issue ready 進 IDD pipeline → `/idd-diagnose #N`
