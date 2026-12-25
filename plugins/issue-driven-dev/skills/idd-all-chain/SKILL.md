---
name: idd-all-chain
user-invocable: false
description: |
  Drive root issue + auto-emergent spawned issues through ONE cluster branch + ONE review PR.
  Recursive shell over /idd-all — sub-skill spawns (sister bug / follow-up finding / tangential / sister concern) detected via spawn manifest, chain-eligible enqueued automatically.
  Use when: root issue likely ripples (refactor with sister bugs / spec change with cross-spec impact / multi-layer feature) and you want single PR review.
  Stops at verified — never auto-close, /idd-close per issue still required.
  防止的失敗：root issue 修完就收工，過程中冒出來的 sister bug / follow-up 散成孤兒 issue，沒人記得要一起 review。
argument-hint: "[#NNN ...] [--bfs] [--review] [--accept-no-cross-model] [--cwd /path/to/clone] e.g. '#28', '#A #B #C --bfs', '#28 --review' (--review opt-in re-opens Foresay confirmation loop at terminal report)"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(jq:*)
  - Bash(uuidgen:*)
  - Bash(mkdir:*)
  - Bash(rm:*)
  - Bash(mv:*)
  - Bash(cat:*)
  - Bash(echo:*)
  - Bash(shasum:*)
  - Bash(sed:*)
  - Bash(tr:*)
  - Bash(cut:*)
  - Bash(sort:*)
  - Bash(seq:*)
  - Bash(grep:*)
  - Bash(awk:*)
  - Bash(printf:*)
  - Bash(date:*)
  - Bash(head:*)
  - Bash(tail:*)
  - Bash(wc:*)
  - Bash(basename:*)
  - Bash(comm:*)
  - Read
  - Glob
  - Grep
  - AskUserQuestion
  - Skill
---

# /idd-all-chain — Auto-Emergent Multi-Issue Solve

Take 1 root issue, recursively solve any chain-eligible spawned issues (from sub-skill sister sweeps / verify follow-ups / mid-plan tangentials / sister concerns), all on **ONE cluster branch** and reviewed via **ONE PR**.

## Bundle epic 的 children 自動入列（#81）

`idd-all-chain #ROOT` 若偵測到 ROOT 是 **bundle epic**（由 `idd-issue --bundle-mode` 建出、body 帶 children 清單），**自動把它的 children 全部 enqueue**，與 chain 自己 spawn 出來的 issue 同等對待。

使用者原話（2026-05-12）：

> 「bundle 處理到最後理論上是 idd-all-chain 的事情，chain 其實只是代表衍生的 issue 都要解玩」

**為什麼**：在使用者的視角，bundle children 與 chain spawns **沒有差別** —— 都是「為了主任務而衍生、等著被解掉的 sub-issue」。差別只存在於實作歷史：children 是**建立時**就知道的，spawns 是**執行中**才冒出來的。要求使用者因為這個實作細節切換 mental model（從 `/idd-all-chain #epic` 改打 `/idd-implement #epic #c1 #c2 #c3 --pr`），是把內部差異外洩成介面負擔。

**偵測**：ROOT 的 body 含 bundle children 區塊（`idd-issue --bundle-mode` 的產出格式），或 ROOT 帶 `epic` label 且有 sub-issue 關聯。偵測不到就照現行行為跑，**不猜**。

**入列後的行為與 chain spawn 完全相同**：同一條 cluster branch、同一個 review PR、每張各自跑完整 lifecycle、停在 verified 不 auto-close。

**兩個邊界**：

1. **`--bundle-mode ordered` 的順序要保留** —— ordered bundle 的 children 之間有相依性，入列順序必須照 body 的宣告順序，不可依 issue number 排序。
2. **epic 本身不跑 implement / verify** —— 它是 bundle 的容器，與 `references/milestone-first-tracking.md` 對 Epic 的判斷一致（沒有單一 root cause、沒有 diff）。epic 在所有 children 都 verified 之後才進入可結案狀態。chain 不對 epic 呼叫 `/idd-all`（`/idd-all` 會拒絕 tracker）：Phase 2 的 `tracker-root` 區塊問 `scripts/tracker-check.py`，是 tracker 就把它還開著的 children 照正文的順序排進 queue（#357）。


## 核心原則

> **`/idd-all-chain` is a thin shell over `/idd-all`.** 90% of pipeline logic stays in `/idd-all` (Phase 0-6 unchanged); chain shell only orchestrates the recursion + cluster branch + cluster PR.

> **Chain stops at verified, never at closed.** The chain keeps close as a human checkpoint: it stops at all-verified state — user runs `/idd-close #ROOT #SPAWN_1 #SPAWN_2 ...` to finalize each issue. (Single-issue `/idd-all` merges and closes after a clean verify since #392; whether the chain follows is #393. Its sub-runs carry `--in-chain`, which keeps them out of `/idd-all`'s close stage.)

> **Chain failure mode = halt + preserve.** If any chained `/idd-all #M --in-chain` ends with verify FAIL (other than one with 0 Blocking findings that left In-scope fixes only, #891), halt the queue, preserve all partial commits on the cluster branch, print abort report. No rebase / revert.

## 與 `/idd-all` 的區別

| Skill | When to use | Issue scope | PR scope |
|-------|-------------|-------------|----------|
| `/idd-all #N` | Single issue lifecycle, single PR | 1 pre-known | 1 PR |
| `/idd-implement #N #M --pr` (cluster-PR mode) | Multi-issue user-pre-known | N pre-known | 1 PR |
| **`/idd-all-chain #N`** | **Root + auto-emergent ripple, single PR** | **1 root + N hot-emergent** | **1 PR** |

兩個 skill 共存 — chain mode 是 explicit invocation,沒有 default ambiguity (per `docs/design-patterns/default-dilemma.md`)。

## Configuration

Inherits `/idd-all` config protocol (walked-up `.claude/issue-driven-dev.local.json`). Chain-specific cap is hard-coded constants (not config-driven, to avoid config sprawl):

- `chain_max_depth = 3` — applies **per root subtree**: each root starts at depth 0, immediate spawns at depth 1, deepest allowed at depth 3 (v2.60+, #46)
- `chain_max_issues = 10` — **hard cap** as ripple-chain guardrail (per #119: cap 是 ripple subtree 安全上限, 非 batch knob — multi-root batch 應走 `/idd-implement #N #M ... --pr` cluster-pr path 而非 chain). Global cap across all root subtrees combined; both caps apply independently, whichever triggers first wins (v2.60+, #46;v2.71+, #119)

當 spawn 超過 cap 時:仍 file 為 follow-up issue (sub-skill 既有 audit trail 不變),但**不**加進 chain queue。

## Execution

### Step 0: Bootstrap Stage Task List(強制)

**動任何事之前**先用 `TaskCreate` 建 stage-level todo list:

```
TaskCreate(name="preflight", description="Phase 0: 解析 args (≥1 root + optional --bfs/--review)、gh auth、確認每個 root issue 都 OPEN")
TaskCreate(name="parse_review_flag", description="Phase 0: 解析 --review flag → $REVIEW_FLAG (Phase 2 chain loop 傳到 sub-/idd-all --in-chain;Phase 4 final report wording 切換 verify-gated default vs awaiting human acceptance;per #102 Foresay doctrine)")
TaskCreate(name="privacy_scrub_gate", description="每次寫到 GitHub 之前：依 rules/privacy-scrubbing.md 解析 $SCRUB_LEVEL、對全文做語意自審，一律經 gh-egress.sh --scrub-attested 送出")
TaskCreate(name="check_diagnosis_readiness", description="Phase 0.4 (v2.55+ #47, helper extracted v2.57+ #51, multi-root v2.60+ #46): invoke scripts/check-diagnosis-readiness.sh <github-repo> <root1> [<root2> ...] → JSON {ready/not_ready}; not_ready=0 → silent pass; not_ready>0 → AskUserQuestion 3-option (run /idd-diagnose first / proceed anyway / cancel). Placed before cluster branch / manifest creation so cancel has zero side effect.")
TaskCreate(name="existing_work_check", description="Phase 0.4.1 (#366): 對每個 root 呼叫 scripts/check-existing-work.sh，在建 cluster branch 與 manifest 之前;blocked 的 root attended 問、unattended 從 chain 中剔除並記入 Action items;全被剔除則 exit 0")
TaskCreate(name="cap_exceeded_preflight", description="Phase 0.4.5 (v2.71+, #119): fail-fast refuse if N_ROOTS > CHAIN_MAX_ISSUES — cite docs/workflows.md Anti-pattern A3 (P-chain-from-root 多 root 用 batch 跑) + suggest batch /idd-diagnose path. Placed before Phase 0.5 cluster branch so refuse leaves zero side effect. CHAIN_MAX_ISSUES hoisted here (also set in Phase 1 init_queue, kept in sync).")
TaskCreate(name="setup_cluster_branch", description="Phase 0.5: 建 cluster branch — N=1 用 idd/chain-<N>-<slug>, N>1 用 idd/chain-multi-<hash8>-<root1-slug> from default branch + 初始化 spawn manifest schema v2 (root_issues + traversal)")
TaskCreate(name="init_queue", description="Phase 1: QUEUE seeded with all roots (sorted asc), per-root DEPTH_MAP[$root]=0, ROOT_ID_MAP, FAIL_ROOTS set, CHAIN_MAX_DEPTH=3 + CHAIN_MAX_ISSUES=10")
TaskCreate(name="chain_loop", description="Phase 2: 主 loop — DFS push-front / BFS push-back for new spawns, per-root depth cap + global max-issues cap, per-root halt on verify FAIL (Q4 Option C — purge same-root pending, other roots continue)")
TaskCreate(name="open_cluster_pr", description="Phase 3: 開 cluster PR — N=1 title 'chain: <title>', N>1 title 'chain (multi-root): N issues — <root#1 title>', Refs all chained #N (roots first), body cluster overview table 含 root_id 欄位 + per-issue collapsed details")
TaskCreate(name="report_and_stop", description="Phase 4: 印 forest tree printout + per-root PASS/FAIL summary + filed-only-not-chained list, 停在 verified 等 user /idd-close #N #M #K")
```

完成每一步立即 `TaskUpdate → completed`。**靜默完成 = 違規**。

---

### Phase 0: Pre-flight + cluster branch setup

> **Unattended signal + 依賴 gate（v2.92+ #123/#211）**：chain 模式 = `(direct-commit, unattended)`，chain shell 在建 cluster branch 前先：(1) `. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/unattended-state.sh" && mark_unattended "$CWD" "idd-all-chain"`（契約見 `references/unattended-contract.md`；Phase 4 report 後與所有 abort path `clear_unattended`）；(2) superpowers hard gate（`check-plugin-presence.sh claude-plugins-official superpowers || abort`）+ spectra warn（同 idd-all Step 0.35 — 缺席時 unattended chain 中途 abort 留孤兒的正是本 gate 防的）。


#### Step 0.1: Argument Parsing

Same as `/idd-all`,plus:
- Required: ≥1 issue number (root) — N=1 single-root (backward compat) or N>1 multi-root forest
- Optional: `--bfs` flag — select BFS traversal mode (default = DFS)
- Optional: `--accept-no-cross-model`: go on without the cross-model seat when its quota is used up (#629)
- Optional: `--cwd /path/to/clone` for cross-repo invocation

```bash
# >>> arg-parse
# #656: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 64; }
declare -a ROOT_ISSUES=()
TRAVERSAL="dfs"   # default
CWD_FLAG=""
ACCEPT_NO_XM=""   # "" | "--accept-no-cross-model"
REVIEW_FLAG=""    # "" | "--review" — set by --review flag (v2.65+ #102)
# #598: a shift loop, not `for ((i=0; i<${#ARGS[@]}; i++))` — zsh arrays start at 1, so an index loop from 0
# never reads the last argument under zsh (the shell of Claude Code's Bash tool).
while [ $# -gt 0 ]; do
  arg=${1}; shift
  case "$arg" in
    \#[0-9]*)
      ROOT_ISSUES+=("${arg#\#}") ;;
    --bfs)
      TRAVERSAL="bfs" ;;
    --review)
      # v2.65+ #102 — opt-in re-open Foresay confirmation loop.
      # Propagated to each chained /idd-all #M --in-chain in Phase 2 so per-issue
      # Phase 6 reports also reflect; Phase 4 chain final report also dispatches.
      # Orchestrator-scope messaging-only effect (per #108 DA3) — does NOT make chain wait. Per MANIFESTO
      # "Human-in-the-loop: IDD 即 Foresay Confirmation Protocol" doctrine.
      REVIEW_FLAG="--review" ;;
    --accept-no-cross-model) ACCEPT_NO_XM="--accept-no-cross-model" ;;   # #629, #633: passed on to every sub-run
    --cwd=*) CWD_FLAG="${arg#--cwd=}" ;;
    --cwd)   CWD_FLAG="${1:-}"; [ $# -gt 0 ] && shift ;;
  esac
done
[ ${#ROOT_ISSUES[@]} -eq 0 ] && abort "Usage: /idd-all-chain #NNN [#MMM ...] [--bfs] [--review] [--accept-no-cross-model] [--cwd /path]"

# Sort roots ascending for deterministic hash + lowest-root-first slug selection
IFS=$'\n' ROOT_ISSUES_SORTED=($(sort -n <<<"${ROOT_ISSUES[*]}"))
unset IFS

N_ROOTS=${#ROOT_ISSUES_SORTED[@]}
LOWEST_ROOT=$(printf '%s\n' "${ROOT_ISSUES_SORTED[@]}" | head -1)   # no 0-based index: zsh arrays start at 1 (#598)
ROOT_ISSUE="$LOWEST_ROOT"   # legacy alias: many downstream blocks refer to the "primary" root
# <<< arg-parse
```

#### Step 0.2: Working tree resolution

Same as `/idd-all` Step 0.2 (CWD / GITHUB_REPO / CONFIG_PATH discovery)。

#### Step 0.3: Universal pre-flight gates

```bash
# #656: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }
# 1. Git repo
git -C "$CWD" rev-parse --git-dir > /dev/null 2>&1 || abort "'$CWD' is not a git repo"
# 2. gh auth
gh auth status > /dev/null 2>&1 || abort "gh CLI not authenticated"
# 3. Every root issue exists + OPEN
for r in "${ROOT_ISSUES_SORTED[@]}"; do
  STATE=$(gh issue view "$r" -R "$GITHUB_REPO" --json state -q .state 2>/dev/null) \
    || abort "Issue #$r not found in $GITHUB_REPO"
  [ "$STATE" = "OPEN" ] || abort "Issue #$r state=$STATE (must be OPEN)"
done
```

#### Step 0.4 (NEW, v2.55+ #47): Diagnosis-readiness check

Chain 預期 root issue 已 spec 收斂(有 `## Diagnosis` comment)。沒收斂就跑 chain → unattended idd-diagnose Layer V 自動 `proceed anyway` → idd-implement 基於 vague spec 做 design 猜測 → 6-AI verify 抓不到根本問題(因為 reviewers 也只看到 partial spec)。

**Why ASK not BLOCK**:fresh-issue + quick-iter scenarios 有時 explicit 想跳過 prior diagnose;hard block 太嚴。AskUserQuestion + audit trail 是 IC_R011 canonical pattern 的 balance point。

**Why placed here (before cluster branch / manifest creation)**:user 選 `cancel` 時 zero side effect to clean — 不會留 dangling branch / manifest。

##### Detection (bash)

Delegated to `scripts/check-diagnosis-readiness.sh` (v2.57.0+, #51) — variadic helper following `manifest-append.sh` precedent. v1 single-root invocation;ready for #46 multi-root extension to call with multiple issue numbers without API change.

```bash
# #656: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }
# Helper script does the per-issue gh+jq detection (a comment whose heading is `## Diagnosis`, #53 and #458).
# Returns: {"ready":[N,...],"not_ready":[N,...]} JSON to stdout.
# Exit: 0 success / 1 gh-jq failure / 2 usage error.
# Multi-root (v2.60+, #46): pass all roots in one invocation; helper aggregates.
set -e

# #357: a tracker root never has a Diagnosis (/idd-diagnose refuses it); the loop queues its children instead, so it
# is not asked about. A root tracker-check cannot read is asked about, as before.
ASK_ROOTS=()
for r in "${ROOT_ISSUES_SORTED[@]}"; do
  TRK=0; python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tracker-check.py" check --repo "$GITHUB_REPO" "$r" > /dev/null 2>&1 || TRK=$?
  [ "$TRK" = 3 ] || ASK_ROOTS+=("$r")
done
if [ "${#ASK_ROOTS[@]}" -eq 0 ]; then
  READINESS_JSON='{"ready":[],"not_ready":[]}'
else
  READINESS_JSON=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-diagnosis-readiness.sh" \
                    "$GITHUB_REPO" "${ASK_ROOTS[@]}")
fi

# Parse: count not_ready entries (aggregated across all roots).
NOT_READY_COUNT=$(printf '%s\n' "$READINESS_JSON" | jq -r '.not_ready | length')
NOT_READY_LIST=$(printf '%s\n' "$READINESS_JSON" | jq -r '.not_ready | map(tostring) | join(", #")')

# Defensive: jq failure → abort (helper script already failed-fast via exit 1 to stderr,
# but if jq parse here also fails the abort still fires).
if ! [[ "$NOT_READY_COUNT" =~ ^[0-9]+$ ]]; then
  abort "Diagnosis-readiness parse failed: helper output not parsable JSON. Investigate scripts/check-diagnosis-readiness.sh output."
fi
```

If `NOT_READY_COUNT == 0` → diagnosis comment exists → silent pass, fall through to Step 0.5。

If `NOT_READY_COUNT > 0` → no diagnosis comment → enter the AskUserQuestion deliberation moment described below。

##### AskUserQuestion deliberation (prose — NOT a bash function call)

> **Why prose instead of bash**: `AskUserQuestion` is a Claude Code tool invoked at the agent level, **not** a binary on `$PATH` or a shell function. Embedding `AskUserQuestion(...)` inside a fenced bash block was a category error caught in /idd-verify #47 (P1 finding 2). The agent reads the bash detection logic, branches at the agent level on `NOT_READY_COUNT > 0`, then handles the deliberation as described in prose here. Same pattern as `idd-all/SKILL.md` Phase 0.5 ask-policy interaction.

When `NOT_READY_COUNT > 0`, the agent invokes the **AskUserQuestion** tool with this question structure (per IC_R011 canonical 3-option pattern). For single-root invocations the question names that one issue; for multi-root invocations the question aggregates all not-ready roots in one prompt (NO repeated AskUserQuestion per root):

> "Root issue(s) #${NOT_READY_LIST} 沒有 diagnosis comment(${NOT_READY_COUNT} 個 root not ready)。沒 diagnose 跑 chain 風險:unattended idd-diagnose Layer V 自動 proceed 可能基於 vague spec 做出 design 猜測。怎麼處理?"
>
> Options (default = first):
> - **`run /idd-diagnose first`** — halt chain + preserve nothing (本 step 前無 branch/manifest) + 提示跑 `/idd-diagnose #${NOT_READY_LIST}`(batch mode 一次補完),完成後重 invoke `/idd-all-chain`
> - **`proceed anyway`** — 繼續 chain;對**每個 not-ready root** PATCH issue body 加 `### Chain pre-flight: diagnosis bypassed` audit section
> - **`cancel`** — abort + 印 cleanup commands (本 step 前無 side effect,只 exit)

Based on the user's selection:

- **`run /idd-diagnose first`** → echo `"→ Halt: please run /idd-diagnose #${NOT_READY_LIST} first, then re-invoke /idd-all-chain"`, then `exit 0` (clean halt — user's deliberate choice, not an error)
- **`proceed anyway`** → for each issue in the `.not_ready` array, invoke the proceed-anyway audit trail PATCH bash below (substituting `$ROOT_ISSUE` for each not-ready issue number), then continue to Step 0.5
- **`cancel`** → echo `"→ Aborted by user. No state changes made (Phase 0.4 ran before any branch/manifest creation)."`, then `exit 0`

##### proceed-anyway audit trail PATCH (bash)

```bash
# Build audit block (defined as inline expansion, not a function — avoids
# forward-reference issues caught in /idd-verify #47 P1 finding 3).
AUDIT_BLOCK=$(cat <<EOF

### Chain pre-flight: diagnosis bypassed

- **At**: $(date -u +%Y-%m-%dT%H:%M:%SZ) by /idd-all-chain
- **User choice**: proceed anyway despite no diagnosis comment
- **Implication**: chain went through /idd-all which ran idd-diagnose unattended;Layer V might have triggered with auto-'proceed' default
EOF
)

# 讀不到正文就不寫：只剩 audit block 的 NEW_BODY 過得了空 body 防護，會把正文蓋掉（#427）。看 gh 的結束碼，
# 不看正文是不是空的：只有標題的 issue 正文是空的，照寫。
CURRENT_BODY=$(gh issue view "$ROOT_ISSUE" -R "$GITHUB_REPO" --json body -q .body) \
  || { echo "⚠ #$ROOT_ISSUE: proceed-anyway audit not written (the body could not be read) — list it in the Phase 4 report" >&2; exit 0; }

# The audit goes above the first `---` of the first 50 lines, else on top with a `---` of its own. The helper keeps every
# other byte; the pieces used to pass through `echo`, and zsh's echo reads `\nu` and `\cdot` in them (#802).
NEW_BODY=$(printf '%s' "$CURRENT_BODY" | IDD_BLOCK="$AUDIT_BLOCK" python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-body.py" insert-audit) \
  || { echo "⚠ #$ROOT_ISSUE: proceed-anyway audit not written (the new body could not be composed) — list it in the Phase 4 report" >&2; exit 0; }

# （#427）經 gh-egress.sh 寫回；$SCRUB_LEVEL 依 rules/privacy-scrubbing.md 解析，與這一行同一次工具呼叫。
# 被拒或失敗時 chain 照常進行（使用者已選 proceed anyway），印一行，Phase 4 的報告照它列出。
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$ROOT_ISSUE" --repo "$GITHUB_REPO" --body "$NEW_BODY" --scrub-attested "$SCRUB_LEVEL" >/dev/null \
  || echo "⚠ #$ROOT_ISSUE: proceed-anyway audit not written (gh-egress exit $?) — list it in the Phase 4 report" >&2
```

> **#46 multi-root extension hook** (v2.57.0+, #51 shipped): detection logic is now extracted to `plugins/issue-driven-dev/scripts/check-diagnosis-readiness.sh` with variadic positional signature `<github-repo> <issue-number> [<issue-number>...]` returning `{"ready":[N,...],"not_ready":[N,...]}` JSON. v1 single-root invocation; ready for #46 multi-root chain to call with multiple issue numbers + aggregate AskUserQuestion across roots without API change. See `references/chain-flow.md` for canonical signature.

> **Removed pseudo-fallback for unattended caller**: 早期 design 含 `IN_CHAIN_CONTEXT` env var 偵測作 unattended fallback,但實際 repo 中**無任何 producer** sets this var(/idd-verify #47 P1 finding 1)。`/idd-all-chain` 是 user-invoked deliberation moment,沒 unattended caller path,該 env detection 是 dead code,移除。若未來真有 unattended caller,需明確設計 producer + 文件化 detection convention。

#### Step 0.4.1: Existing-work check（#366）

與上面的 diagnosis-readiness 並列、同樣在建 cluster branch 與 manifest **之前**（user 在這裡停下時沒有任何東西要清）：對每個 root 問「是否已有 PR 或 branch 在處理它」。查詢只有一個實作 `scripts/check-existing-work.sh`（契約 [`references/pr-issue-matching.md`](../../references/pr-issue-matching.md)，行為 spec `idd-existing-work-lookup`）；本 skill 不自帶 PR 比對。每個 root 的 verdict 處置與 `idd-all` Step 0.5.1 的表**相同**（`clear` 繼續；`unknown` 印出並繼續；`resume` 在該 branch 上繼續；`blocked` attended 問三選一、unattended 停該 root），不在此重寫一份。

```bash
# 區塊自己帶值（#414）：換成這次的 root issue 號（空白分隔）、repo 與工作目錄，保留單引號
ROOTS='<N …>'; GITHUB_REPO='<OWNER/REPO>'; CWD='<CWD>'
LIST=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issues="$ROOTS" repo="$GITHUB_REPO" dir="$CWD") || exit 1   # 沒填、空的清單都在這裡停：迴圈跑零次不算檢查過
EW_JSON=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-existing-work.sh" --cwd "$CWD" "$GITHUB_REPO" $(printf '%s' "$LIST")) || EW_JSON='{}'   # 不是空字串：jq 收到空輸入什麼都不印，verdict 會變成空的
for ROOT_ISSUE in $(printf '%s' "$LIST"); do
  V=$(printf '%s' "$EW_JSON" | jq -r --arg n "$ROOT_ISSUE" '.issues[$n].verdict // "unknown"')
  R=$(printf '%s' "$EW_JSON" | jq -r --arg n "$ROOT_ISSUE" '.issues[$n].reason // "lookup produced no result"')
  echo "→ Existing work: #$ROOT_ISSUE verdict=$V ${R:+($R)}"   # 一定要印 —— 模型只看得到 Bash 輸出
done
```

unattended 時 `blocked` 的 root 從 `ROOT_ISSUES_SORTED` 剔除（連同它的 N_ROOTS 計數，讓 Step 0.4.5 的上限檢查用剔除後的數量），並把一行記進最終報告的 `## Action items (require human review)`；全部 root 都被剔除時 `exit 0`（一次乾淨的停止，不是錯誤）。

剔除之後、建 cluster branch 之前跑一次 spec preflight（#646；每張 sub-run 不再問）：`bash "${CLAUDE_PLUGIN_ROOT}/scripts/spec-preflight-early.sh" --cwd "$CWD" --repo "$GITHUB_REPO" --interaction unattended`，每個 root 各帶一個 `--issue`。以 3 結束就停下，把它印的每一行告訴使用者（`linked-worktree` 時裡面有建獨立 clone 與用 `--cwd` 重跑的指令，#880），什麼都還沒有建。

再照 `/idd-all` Step 0.66 探測一次跨模型那一席（#629、#633），整條 chain 只在這裡說一次。額度用完而沒帶 `--accept-no-cross-model` 時用 AskUserQuestion 問：照跑（每張都不含那一席，報告照實寫）或先不跑。chain 裡的 sub-run 是無人值守的，自己帶這個旗標，所以 verify 不會因探測停下；沒有跑那一席的 issue 照樣算 verified，cluster PR 的說明寫出是哪幾張，因為合併由人決定。萬一 sub-run 仍以 `Verify stopped:` 結束，它的 phase 不是 verified，照 Phase 2 當成那個 root 沒過，其他 root 繼續。

#### Step 0.4.5: Cap-exceeded fail-fast preflight (v2.71+, #119)

當 user 傳入的 root 數量 > `CHAIN_MAX_ISSUES`(hard cap=10,per Configuration 段)時,**fail-fast refuse** 並 cite `docs/workflows.md` Anti-pattern A3(P-chain-from-root 多 root 用 batch 跑)。Placed before Phase 0.5 cluster branch / manifest creation,refuse 留零 side effect。

> **Why fail-fast not silent-truncate**:Pre-v2.71 行為是 user 傳 14 roots → Phase 2 loop 處理到第 10 個 break,剩下 4 個 root 被 "filed only, not chained" silent truncate。User 看不出有 4 個沒被處理(#103 F4 "irreversible side effect" failure mode)。本 step 把 quantitative gate 移到 Phase 0,**user 看到 refuse 即知**該換 path(batch `/idd-diagnose` + per-cluster `/idd-all`),而不是等 chain 跑完才發現一半工作沒做。
>
> **Why hard refuse not warn-continue**:per #119 reframing decision,cap 是 ripple-chain guardrail(N>cap = 設計初衷外的使用場景),不是 batch knob。`docs/workflows.md` A3 文件 already 教育 user「14 sibling roots 不適合 chain」;skill 端 fail-fast 強制 explicit choice(narrow scope 或 switch path),消除 silent partial-success 失敗模式。

```bash
# #656: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }
# Phase 0.4.5: cap-exceeded fail-fast preflight (#119)
# 區塊自己帶值（#414）：換成 Step 0.4.1 剔除之後還要跑的 root issue 號（空白分隔），保留單引號。
# 沒填、空的清單都在這裡停：空的計數當成 0 就會通過上限。
ROOTS='<N …>'
LIST=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issues="$ROOTS") || exit 1
N_ROOTS=$(printf '%s\n' "$LIST" | grep -c .)
# CHAIN_MAX_ISSUES is also set in Phase 1 init_queue; a change to one must mirror the other.
CHAIN_MAX_ISSUES=10   # matches Phase 1 init_queue value (line ~377)

if (( N_ROOTS > CHAIN_MAX_ISSUES )); then
  abort "$N_ROOTS roots exceeds chain_max_issues=$CHAIN_MAX_ISSUES (hard cap as ripple-chain guardrail).
本 invocation 看起來不適合 chain (N roots 大於 ripple chain 安全上限)。
Per docs/workflows.md Anti-pattern A3 (P-chain-from-root 多 root 用 batch 跑):
  → 應走 batch /idd-diagnose $(printf '%s\n' "$LIST" | sed 's/^/#/' | tr '\n' ' ') + (P-atomic 或 P-cluster-pr) per cluster
  → 或 narrow scope 到 single root + ripple-chain semantic"
fi
```

#### Step 0.5: Cluster branch setup

```bash
# #656: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }
# Working tree must be clean
[ -z "$(git -C "$CWD" status --porcelain)" ] || abort "Cluster branch needs clean working tree"

# Must be on default branch
DEFAULT=$(gh repo view "$GITHUB_REPO" --json defaultBranchRef -q .defaultBranchRef.name)
CURRENT=$(git -C "$CWD" branch --show-current)
[ "$CURRENT" = "$DEFAULT" ] || abort "Cluster branch must start from $DEFAULT (currently on $CURRENT)"

# Concurrent-session isolation (#947, #850): the abort above is the floor — refuse, don't yank. NEVER manually
# stash+checkout a shared tree that may hold another session's WIP. When this folder is not free, the chain runs in a
# standalone clone, not a linked worktree (the spec preflight stops in one): make it with
#   python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" create <lowest root> --repo-root "$CWD"
# and start the chain again with --cwd <the folder it prints> (.claude/worktrees/clone-<lowest root>/). `idd-close` of
# that root, run from the main folder, removes it once everything in it is on origin. references/worktree-isolation.md → "Cluster branch".

# Build cluster branch name — dispatch on N
TITLE=$(gh issue view "$LOWEST_ROOT" -R "$GITHUB_REPO" --json title -q .title) || abort "Could not read the title of #$LOWEST_ROOT (gh's reason is above)."
# Empty when the title has no a-z or 0-9: the name then has no slug and no `-` before it (#935).
SLUG=$(printf '%s\n' "$TITLE" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/lib/branchname.py" slug) || abort "No slug for #$LOWEST_ROOT (the reason is above)."

if [ $N_ROOTS -eq 1 ]; then
  # N=1: backward-compatible naming
  CLUSTER_BRANCH="idd/chain-${LOWEST_ROOT}${SLUG:+-${SLUG}}"
else
  # N>1: hash-based naming. Hash = first 8 hex of sha256 over sorted-asc roots joined by '-'.
  # Slug = lowest root's title slug.
  ROOTS_JOINED=$(IFS=-; echo "${ROOT_ISSUES_SORTED[*]}")
  HASH8=$(printf '%s' "$ROOTS_JOINED" | shasum -a 256 | cut -c1-8)
  CLUSTER_BRANCH="idd/chain-multi-${HASH8}${SLUG:+-${SLUG}}"

  # hash8 collision fallback → hash16
  if git -C "$CWD" show-ref --verify --quiet "refs/heads/$CLUSTER_BRANCH"; then
    HASH16=$(printf '%s' "$ROOTS_JOINED" | shasum -a 256 | cut -c1-16)
    CLUSTER_BRANCH="idd/chain-multi-${HASH16}${SLUG:+-${SLUG}}"
    echo "→ hash8 collision detected; retrying with hash16: $CLUSTER_BRANCH" >&2

    # hash16 double-collision (extremely rare) → abort
    if git -C "$CWD" show-ref --verify --quiet "refs/heads/$CLUSTER_BRANCH"; then
      abort "Cluster branch '$CLUSTER_BRANCH' (hash16) also exists. Manual cleanup required: git -C $CWD branch -D <existing-chain-multi-*>"
    fi
  fi
fi

# Refuse if branch already exists (single-root naming collision: chain re-run requires manual cleanup)
if [ $N_ROOTS -eq 1 ] && git -C "$CWD" show-ref --verify --quiet "refs/heads/$CLUSTER_BRANCH"; then
  abort "Cluster branch '$CLUSTER_BRANCH' already exists. Run: git -C $CWD branch -D $CLUSTER_BRANCH or pick a different root issue."
fi

git -C "$CWD" checkout --no-overwrite-ignore -b "$CLUSTER_BRANCH" || abort "Could not make $CLUSTER_BRANCH (git's reason is above)."
echo "→ Cluster branch created: $CLUSTER_BRANCH (N=$N_ROOTS roots: ${ROOT_ISSUES_SORTED[*]}, traversal=$TRAVERSAL)"
```

#### Step 0.6: Initialize spawn manifest

Per `references/spawn-manifest.md` schema v2 (v2.60+, #46: multi-root + traversal):

```bash
MANIFEST_DIR="$CWD/.claude/.idd/state"
MANIFEST="$MANIFEST_DIR/chain-spawned-issues.json"
mkdir -p "$MANIFEST_DIR"

SESSION_ID=$(uuidgen)
# Build root_issues JSON array from sorted bash array
ROOTS_JSON=$(printf '%s\n' "${ROOT_ISSUES_SORTED[@]}" | jq -R 'tonumber' | jq -s .)

jq -n \
  --argjson roots "$ROOTS_JSON" \
  --arg session "$SESSION_ID" \
  --arg traversal "$TRAVERSAL" \
  '{
    schema_version: 2,
    session_id: $session,
    root_issues: $roots,
    traversal: $traversal,
    spawned: []
  }' > "$MANIFEST"

echo "→ Spawn manifest initialized: $MANIFEST (session=$SESSION_ID, roots=${ROOT_ISSUES_SORTED[*]}, traversal=$TRAVERSAL)"
```

---

### Phase 1: Initialize chain state

```bash
# Multi-root forest state (v2.60+, #46)
declare -a QUEUE=("${ROOT_ISSUES_SORTED[@]}")     # seed with all roots in sorted order
declare -A DEPTH_MAP=()                            # issue_num → depth within its root's subtree
declare -A ROOT_ID_MAP=()                          # issue_num → owning root_id (which subtree)
# Keys are written without quotes: zsh keeps the quotes as part of the key, and a later ${MAP[$n]} then finds nothing.
declare -A PROCESSED=()                            # issue → "verified" | "failed" | "meeting" | "tracker" | "open: <its In-scope fix rows>" (#891)
declare -a CHAINED_ORDER=()                        # ordered list for cluster PR body: the verified issues and the ones left open
declare -A FAIL_ROOTS=()                           # root_id → 1 when that root's subtree failed
FAILED_ROOTS=""                                    # the same roots as words, for messages (zsh has no ${!MAP[*]})
declare -a FAILED_AT=()                            # ordered list of failing issues (for Phase 4 report)
declare -a MEETINGS=()                             # issues of type meeting: no code, no verify; they wait for a person (#384)

# Each root starts at depth 0 in its own subtree
for r in "${ROOT_ISSUES_SORTED[@]}"; do
  DEPTH_MAP[$r]=0
  ROOT_ID_MAP[$r]="$r"
done

# Cap values (v2.60+, #46 D3: max-depth=3 primary + max-issues=10 safety net, independent apply)
CHAIN_MAX_DEPTH=3
CHAIN_MAX_ISSUES=10
```

---

### Phase 2: Main chain loop

DFS (default) pushes new spawns to **front** of queue (rich subtree first); BFS pushes to **back** (level-by-level across roots). Per-root verify FAIL halts only that root's subtree — other roots' subtrees continue. A verify FAIL with 0 Blocking findings, whose only rows to fix are `In-scope fix`, does not halt its root (#891): `--in-chain` runs fix Blocking findings only, so nothing went wrong in that run; the issue goes into the PR, and Phase 3 and Phase 4 say that its rows are open. Per-root `CHAIN_MAX_DEPTH=3` independently; `CHAIN_MAX_ISSUES=10` global cap.

```bash
while [ ${#QUEUE[@]} -gt 0 ]; do
  # Global cap check (max-issues=10 applies to total across all root subtrees)
  if [ ${#PROCESSED[@]} -ge $CHAIN_MAX_ISSUES ]; then
    echo "⚠ chain_max_issues=$CHAIN_MAX_ISSUES reached. Remaining queue (filed but NOT chained): ${QUEUE[*]} (per docs/workflows.md anti-pattern A3)"
    break
  fi

  # >>> queue-pop
  # #606: zsh arrays start at 1, so ${QUEUE[0]} is empty there; the slice gives the front element in bash and zsh
  CURRENT="${QUEUE[@]:0:1}"
  QUEUE=("${QUEUE[@]:1}")   # pop front (same for both DFS and BFS — only push semantics differ)
  # <<< queue-pop
  CURRENT_ROOT="${ROOT_ID_MAP[$CURRENT]}"

  # If the issue's owning root has already FAILed (Q4 Option C: per-root halt),
  # skip it. Defensive — queue should already be filtered, but cover concurrent
  # FAIL during long /idd-all invocation.
  if [ -n "${FAIL_ROOTS[$CURRENT_ROOT]:-}" ]; then
    echo "  ⊘ #$CURRENT skipped (root #$CURRENT_ROOT subtree already FAILed earlier)"
    continue
  fi

  # >>> tracker-root
  # #357: a tracker (the Epic of a bundle) is not run: /idd-all refuses it, and a run that did not reach verified
  # would drop the rest of its root. Its open children are put in front of the queue in the order its body lists
  # them, under the same root, so a verify FAIL of one halts the ones after it, as for a spawn.
  TRK=0; python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tracker-check.py" check --repo "$GITHUB_REPO" "$CURRENT" > /dev/null 2>&1 || TRK=$?
  if [ "$TRK" = 3 ]; then
    KIDS=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tracker-check.py" children --repo "$GITHUB_REPO" "$CURRENT") || KIDS=""
    PROCESSED[$CURRENT]="tracker"
    NEW_KIDS=()
    for k in $(printf '%s' "$KIDS"); do
      [ -z "${ROOT_ID_MAP[$k]:-}" ] || continue   # already in the queue, or already run
      ROOT_ID_MAP[$k]="$CURRENT_ROOT"; DEPTH_MAP[$k]=$((${DEPTH_MAP[$CURRENT]} + 1)); NEW_KIDS+=("$k")
    done
    QUEUE=(${NEW_KIDS[@]+"${NEW_KIDS[@]}"} ${QUEUE[@]+"${QUEUE[@]}"})
    echo "◆ #$CURRENT is a tracker: it is not run. Its open children, queued in the order of its body: ${NEW_KIDS[*]:-none}"
    continue
  fi
  # <<< tracker-root

  echo ""
  echo "════════════════════════════════════════"
  echo "Chain processing #$CURRENT (depth=${DEPTH_MAP[$CURRENT]}, root_id=$CURRENT_ROOT, traversal=$TRAVERSAL)"
  echo "════════════════════════════════════════"

  # Capture pre-invocation manifest length
  PRE_LEN=$(jq '.spawned | length' "$MANIFEST")

  # Invoke /idd-all in chain context. Export current root_id so sub-skills can
  # propagate it to manifest-append.sh (per D1 schema v2 root_id field).
  # Propagate $REVIEW_FLAG (v2.65+ #102) so each per-issue Phase 6 report also
  # reflects the verify-gated vs awaiting-human-acceptance disposition.
  # ${REVIEW_FLAG:+ $REVIEW_FLAG} appends with a leading space ONLY when set,
  # avoiding a stray space when REVIEW_FLAG="" — otherwise args parse fragility.
  export IDD_CHAIN_CURRENT_ROOT_ID="$CURRENT_ROOT"
  Skill(skill="issue-driven-dev:idd-all", args="#$CURRENT --in-chain --cwd $CWD${REVIEW_FLAG:+ $REVIEW_FLAG}${ACCEPT_NO_XM:+ $ACCEPT_NO_XM}")
  unset IDD_CHAIN_CURRENT_ROOT_ID

  # Determine /idd-all completion state — read latest verify comment phase
  PHASE=$(gh issue view "$CURRENT" -R "$GITHUB_REPO" --json body -q .body \
      | grep -oE 'Phase\*\*: [a-z-]+' | head -1 | awk '{print $NF}')

  # Filled in after the sub-run, as Phase 4 of /idd-all judges it: no when none of the Blocking and In-scope fix rows of
  # the newest verify report of #$CURRENT is a security vulnerability, yes otherwise. Left empty it counts as yes.
  SECURITY_LEFT=''
  # >>> phase-dispatch
  # #384: a meeting ends at diagnosed on purpose: it did not fail, and nothing else of its root is dropped for it
  ROUTE=code
  [ "$PHASE" = verified ] || ROUTE=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/run-route.sh" --cwd "$CWD" --repo "$GITHUB_REPO" --issue "$CURRENT" --base "$DEFAULT")
  # #891: a run in a chain fixes Blocking findings only. One that ends at needs-fix with 0 Blocking did all it may do, so
  # its root goes on and the rows it left are named. `gate` reads the newest report of this account with verify-gate.py, and
  # only one about HEAD. OPEN stays empty, and the issue is a failure as before, when it cannot be read, a requirement
  # is not met or a row waits for a maintainer.
  # A security vulnerability among the rows is a failure too, and Phase 3 publishes nothing: the record is in the clone.
  OPEN=""
  if [ "$PHASE" = needs-fix ] && [ "${SECURITY_LEFT:-}" != no ]; then
    git -C "$CWD" config --local --add "branch.$(git -C "$CWD" branch --show-current).iddwithheld" "#$CURRENT" \
      || echo "⚠ the record for Phase 3 could not be written: do not push this branch"
    echo "⚠ #$CURRENT left a security vulnerability open, or nobody said that it did not (SECURITY_LEFT='${SECURITY_LEFT:-}'): its root fails, and Phase 3 pushes nothing"
  fi
  [ "$PHASE" != needs-fix ] || [ "${SECURITY_LEFT:-}" != no ] || OPEN=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/close-stage.py" gate --cwd "$CWD" --repo "$GITHUB_REPO" \
      --issue "$CURRENT" --sha "$(git -C "$CWD" rev-parse HEAD)" --read-only yes \
    | jq -r 'select(.status == "not_clean" and .blocking == 0 and .needs_decision == 0 and .coverage_complete == true and .in_scope > 0)
        | (.in_scope_rows | map("row \(.row) (\(.severity)): \(.finding[:80])") | join("; ")) + " — " + .verify_url')
  case "$ROUTE:$PHASE${OPEN:+:open}" in
    meeting:*)
      PROCESSED[$CURRENT]="meeting"
      MEETINGS+=("$CURRENT")
      echo "◆ #$CURRENT is a meeting (phase=${PHASE:-not synced}): nothing was implemented or verified; it waits for a person, and the rest of root #$CURRENT_ROOT goes on"
      ;;
    *:verified)
      PROCESSED[$CURRENT]="verified"
      CHAINED_ORDER+=("$CURRENT")
      echo "✓ #$CURRENT verified (root_id=$CURRENT_ROOT)"
      ;;
    *:needs-fix:open)
      PROCESSED[$CURRENT]="open: $OPEN"
      CHAINED_ORDER+=("$CURRENT")
      printf '%s\n' "△ #$CURRENT verify FAIL with 0 Blocking — In-scope fixes left open, root #$CURRENT_ROOT goes on: $OPEN"
      ;;
    *)
      PROCESSED[$CURRENT]="failed"
      FAIL_ROOTS[$CURRENT_ROOT]=1
      FAILED_ROOTS="$FAILED_ROOTS #$CURRENT_ROOT"
      FAILED_AT+=("$CURRENT")
      echo "✗ #$CURRENT verify FAIL (phase=$PHASE) — halting root #$CURRENT_ROOT subtree"

      # Per-root halt (Q4 Option C, D4): remove from QUEUE all pending issues
      # whose owning root == CURRENT_ROOT. Other roots' subtrees continue.
      NEW_QUEUE=()
      PURGED=()
      for q in "${QUEUE[@]}"; do
        if [ "${ROOT_ID_MAP[$q]}" = "$CURRENT_ROOT" ]; then
          PURGED+=("$q")
        else
          NEW_QUEUE+=("$q")
        fi
      done
      QUEUE=("${NEW_QUEUE[@]}")

      if [ ${#PURGED[@]} -gt 0 ]; then
        echo "  → purged from queue (same root_id=$CURRENT_ROOT): ${PURGED[*]}"
      fi
      echo "  → other root subtrees continue (failed roots:$FAILED_ROOTS)"
      continue
      ;;
  esac
  # <<< phase-dispatch

  # Read newly added manifest entries (PRE_LEN .. now)
  POST_LEN=$(jq '.spawned | length' "$MANIFEST")
  if [ $POST_LEN -gt $PRE_LEN ]; then
    NEW_SPAWN_INDICES=$(seq $PRE_LEN $((POST_LEN - 1)))
    for idx in $(printf '%s' "$NEW_SPAWN_INDICES"); do
      SPAWN=$(jq ".spawned[$idx]" "$MANIFEST")
      SPAWN_NUM=$(printf '%s\n' "$SPAWN" | jq -r '.issue_number')
      SAME_FILE=$(printf '%s\n' "$SPAWN" | jq -r '.same_file_as_root')
      SAME_SKILL=$(printf '%s\n' "$SPAWN" | jq -r '.same_skill_as_root')
      KIND=$(printf '%s\n' "$SPAWN" | jq -r '.spawn_kind')
      CURRENT_DEPTH="${DEPTH_MAP[$CURRENT]}"
      NEXT_DEPTH=$((CURRENT_DEPTH + 1))

      # Eligibility check (per spec: same_file OR same_skill OR sister-bug)
      if [ "$SAME_FILE" = "true" ] || [ "$SAME_SKILL" = "true" ] || [ "$KIND" = "sister-bug" ]; then
        # Per-root depth check (D3: max-depth applies per root subtree independently)
        if [ $NEXT_DEPTH -le $CHAIN_MAX_DEPTH ]; then
          # Global max-issues check (D3: max-issues applies to total)
          if [ $((${#PROCESSED[@]} + ${#QUEUE[@]} + 1)) -le $CHAIN_MAX_ISSUES ]; then
            # Push semantics dispatch (D2: DFS=push-front, BFS=push-back)
            if [ "$TRAVERSAL" = "dfs" ]; then
              QUEUE=("$SPAWN_NUM" "${QUEUE[@]}")   # push to front
            else
              QUEUE+=("$SPAWN_NUM")                 # push to back
            fi
            DEPTH_MAP[$SPAWN_NUM]=$NEXT_DEPTH
            ROOT_ID_MAP[$SPAWN_NUM]="$CURRENT_ROOT"   # inherit owning root
            echo "  → enqueued #$SPAWN_NUM (kind=$KIND, depth=$NEXT_DEPTH, root_id=$CURRENT_ROOT, push=${TRAVERSAL})"
          else
            echo "  ⊘ #$SPAWN_NUM eligible but max-issues cap reached — filed only, not chained (per docs/workflows.md anti-pattern A3)"
          fi
        else
          echo "  ⊘ #$SPAWN_NUM eligible but depth>$CHAIN_MAX_DEPTH (per-root) — filed only, not chained"
        fi
      else
        echo "  ⊘ #$SPAWN_NUM ineligible (cross-cutting) — filed only, not chained"
      fi
    done
  fi
done

echo ""
echo "════════════════════════════════════════"
echo "Chain complete: ${#PROCESSED[@]} issues processed (${#FAIL_ROOTS[@]} root subtree(s) FAILed)"
echo "  In the PR: ${CHAINED_ORDER[*]}"
[ ${#MEETINGS[@]} -eq 0 ] || echo "  Meetings, waiting for a person: ${MEETINGS[*]}"
[ ${#FAIL_ROOTS[@]} -gt 0 ] && echo "  Failed roots:$FAILED_ROOTS"
echo "════════════════════════════════════════"
```

---

### Phase 3: Open cluster PR

```bash
# #384: a chain of meetings only made no commit: there is nothing to push, and no pull request to open
if [ "$(git -C "$CWD" rev-list --count "$DEFAULT..$CLUSTER_BRANCH")" = 0 ]; then
  echo "→ No cluster PR: $CLUSTER_BRANCH has no commit. Set PR_URL=none and go on to Phase 4"; exit 0
fi
# #891: a verify left a security vulnerability open (Phase 2 recorded it): a push would publish it
WITHHELD=$(git -C "$CWD" config --local --get-all "branch.$CLUSTER_BRANCH.iddwithheld" | tr '\n' ' ')
if [ -n "$WITHHELD" ]; then
  echo "→ No cluster PR: a security vulnerability is open at ${WITHHELD% }, and nothing of $CLUSTER_BRANCH was pushed. Set PR_URL=withheld and go on to Phase 4"; exit 0
fi
# The privacy level of the pull request's title and body (rules/privacy-scrubbing.md), filled in before the push (#832, #414)
SCRUB_LEVEL='<SCRUB>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" scrub="$SCRUB_LEVEL" || exit 1
# Push cluster branch
git -C "$CWD" push -u origin "$CLUSTER_BRANCH"

# Build refs list — roots first (in sorted order), then chained spawns in CHAINED_ORDER order
# Note: CHAINED_ORDER already contains every processed issue including roots, but we surface
# roots-first for the Refs line per the spec contract.
# A meeting is left out: a merged PR that names it would read as "already merged" the next time (#384).
declare -a REFS_PARTS=()
for r in "${ROOT_ISSUES_SORTED[@]}"; do
  case " ${MEETINGS[*]:-} " in *" $r "*) ;; *) [ "${PROCESSED[$r]:-}" = "tracker" ] || REFS_PARTS+=("$r") ;; esac   # a tracker root has no diff either (#357)
done
for issue in "${CHAINED_ORDER[@]}"; do
  # Skip if already a root (would be duplicate)
  is_root=0
  for r in "${ROOT_ISSUES_SORTED[@]}"; do
    [ "$issue" = "$r" ] && { is_root=1; break; }
  done
  [ $is_root -eq 0 ] && REFS_PARTS+=("$issue")
done
REFS_LIST=$(printf "#%s " "${REFS_PARTS[@]}")

# Build per-issue collapsed sections + cluster overview rows (includes root_id column for multi-root)
OVERVIEW_ROWS=""
DETAILS_BLOCKS=""
OPEN_LIST=""   # the issues whose verify left In-scope fixes open (#891)
LOWEST_ROOT_TITLE=$(gh issue view "$LOWEST_ROOT" -R "$GITHUB_REPO" --json title -q .title)

for issue in "${CHAINED_ORDER[@]}"; do
  ITITLE=$(gh issue view "$issue" -R "$GITHUB_REPO" --json title -q .title)
  HEAD_COMMIT=""   # 有邊界的比對（#348）：#10 不取 #107 的 commit；建不出 pattern 就留空，不用會命中一切的空 --grep
  REF_RE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-ref.py" "$issue") && HEAD_COMMIT=$(git -C "$CWD" log -E --grep="$REF_RE" -1 --format='%h')
  IROOT="${ROOT_ID_MAP[$issue]}"

  # Determine spawn source: if issue is a root, label "root"; else read from manifest
  is_root=0
  for r in "${ROOT_ISSUES_SORTED[@]}"; do
    [ "$issue" = "$r" ] && { is_root=1; break; }
  done
  if [ $is_root -eq 1 ]; then
    SOURCE="root"
  else
    SOURCE=$(jq -r ".spawned[] | select(.issue_number == $issue) | \"\(.spawned_by) \(.spawn_step)\"" "$MANIFEST")
  fi

  IPHASE=verified
  case "${PROCESSED[$issue]:-}" in open:*) IPHASE=needs-fix; OPEN_LIST="$OPEN_LIST #$issue" ;; esac
  OVERVIEW_ROWS+="| #$issue | $IROOT | $SOURCE | $IPHASE | $HEAD_COMMIT |"$'\n'
  DETAILS_BLOCKS+=$'\n'"<details>"$'\n'"<summary>#$issue (root_id=$IROOT) — $ITITLE</summary>"$'\n\n'
  DETAILS_BLOCKS+="See issue #$issue for diagnose / verify / commit history."$'\n\n'"</details>"$'\n'
done

# PR title dispatch on N (D6: PR title format)
if [ $N_ROOTS -eq 1 ]; then
  PR_TITLE="chain: $LOWEST_ROOT_TITLE"
  SUMMARY_LINE="Cluster of ${#CHAINED_ORDER[@]} issues solved as one chain (root #${LOWEST_ROOT} + auto-emergent spawn) via \`/idd-all-chain\` (v2.55+)."
else
  PR_TITLE="chain (multi-root): ${N_ROOTS} issues — $LOWEST_ROOT_TITLE"
  SUMMARY_LINE="Multi-root chain (N=${N_ROOTS} roots: ${ROOT_ISSUES_SORTED[*]}) solved as one cluster via \`/idd-all-chain\` (v2.60+, traversal=${TRAVERSAL}). Total ${#CHAINED_ORDER[@]} processed issues across all root subtrees."
fi

# Compose review-state checklist line with explicit if/else BEFORE heredoc
# interpolation (v2.65.1+ fix for the broken ${VAR:-word} mutex attempt that
# this file shipped with — that idiom returns $VAR when set, not the
# alternative branch, so the --review path leaked the literal `--review` at
# the end of the rendered line. Build the line in a single var, then
# interpolate, so the heredoc only sees the final string.)
VERIFY_CHECKLIST_LINE="- [x] Verify ✓ (per-issue 6-AI ensemble)"
if [ -n "$OPEN_LIST" ]; then   # #891: not every verify passed, so nothing here says that the cluster is ready
  VERIFY_CHECKLIST_LINE="- [ ] Verify: per-issue 6-AI ensemble, FAIL with 0 Blocking at$OPEN_LIST"
  REVIEW_CHECKLIST_LINE="- [ ] **In-scope fixes left open** at$OPEN_LIST: the rows are in the newest verify report of each issue. Correct them on this branch and verify again, or accept them. After the merge, run /idd-close per issue to finalize the cluster (issues: $REFS_LIST; per-issue closing summary, no auto-close trailer)"
elif [ -n "$REVIEW_FLAG" ]; then
  REVIEW_CHECKLIST_LINE="- [ ] **Pending: human acceptance review of cluster PR** (per --review flag) + after merge, run /idd-close per issue to finalize the cluster (issues: $REFS_LIST; per-issue closing summary, no auto-close trailer)"
else
  REVIEW_CHECKLIST_LINE="- [x] **Verify-gated**: per-issue verify PASS — cluster ready to merge → after merge, run /idd-close per issue to finalize the cluster (issues: $REFS_LIST; per-issue closing summary, no auto-close trailer)"
fi

PR_BODY=$(cat <<EOF
Refs $REFS_LIST

## Summary

$SUMMARY_LINE

## Cluster overview

| # | root_id | Spawn source | Phase | PR commit |
|---|---------|-------------|-------|-----------|
$OVERVIEW_ROWS

## Per-issue details
$DETAILS_BLOCKS

## Review status

- [x] Diagnose ✓ for all ${#CHAINED_ORDER[@]} issues
- [x] Implement ✓
$VERIFY_CHECKLIST_LINE
$REVIEW_CHECKLIST_LINE

---

🤖 Generated by /idd-all-chain. **Do NOT add GitHub close trailers** (Closes/Fixes/Resolves) — IDD discipline requires manual /idd-close per issue after merge to enforce checklist gate + per-issue closing summary.
EOF
)

# （#832）PR 的標題與正文也經 gh-egress.sh 送出，隱私等級是這個區塊開頭填的 $SCRUB_LEVEL。
# 結束碼 10 以上是 wrapper 拒絕了標題或正文（原因在它印的那幾行，改掉再送）；10 以下是 gh 失敗。
PR_URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" pr-create --repo "$GITHUB_REPO" \
    --title "$PR_TITLE" \
    --body "$PR_BODY" \
    --base "$DEFAULT" --head "$CLUSTER_BRANCH" --scrub-attested "$SCRUB_LEVEL") \
  || { echo "✗ Phase 3: the cluster PR was not opened (gh-egress exit $?) — branch $CLUSTER_BRANCH is pushed. 10 or more: it refused the title or the body; correct what its lines name and run this block again. Below 10: gh failed; open the PR by hand" >&2; exit 1; }

echo "→ Cluster PR opened: $PR_URL"
```

---

### Phase 4: Final report and stop

報告的最後、清理之前，印出 `. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/unattended-state.sh" && list_not_sent "$CWD"` 的每一行，以及 Step 0.4 印過的 `proceed-anyway audit not written` 各行（#483、#427；`references/unattended-contract.md`〈Not sent〉）。

Phase 4 emits a forest-tree visualization (one tree per root) plus a per-root PASS/FAIL summary plus a flat list of filed-only-not-chained issues. Status icons: `✓` PASS, `✗` FAIL, `△` verify FAIL with 0 Blocking findings, went on with In-scope fixes left open (#891), `⊘` filed but unprocessed (cap or eligibility).

```bash
# Build forest tree printout.
# For each root in ROOT_ISSUES_SORTED, walk its subtree by iterating CHAINED_ORDER + manifest spawns.
FOREST_OUTPUT=""
OPEN_LIST=""; OPEN_ROWS=""   # the issues whose verify left In-scope fixes open, and those rows (#891)
for i in "${CHAINED_ORDER[@]}"; do
  case "${PROCESSED[$i]:-}" in open:*) OPEN_LIST="$OPEN_LIST #$i "; OPEN_ROWS+="  △ #$i: ${PROCESSED[$i]#open: }"$'\n' ;; esac
done
for r in "${ROOT_ISSUES_SORTED[@]}"; do
  # Determine root status
  if [ -n "${FAIL_ROOTS[$r]:-}" ]; then
    R_ICON="✗"
    # Find the failed issue within this root's subtree
    FAILED_AT_THIS_ROOT=""
    for f in "${FAILED_AT[@]}"; do
      if [ "${ROOT_ID_MAP[$f]}" = "$r" ]; then
        FAILED_AT_THIS_ROOT="$f"
        break
      fi
    done
    R_LABEL="root #$r (depth 0) — FAIL at #${FAILED_AT_THIS_ROOT}"
  elif [[ "$OPEN_LIST" == *" #$r "* ]]; then
    R_ICON="△"
    R_LABEL="root #$r (depth 0) — verify FAIL with 0 Blocking, went on"
  elif [ "${PROCESSED[$r]:-}" = "verified" ]; then
    R_ICON="✓"
    R_LABEL="root #$r (depth 0)"
  elif [ "${PROCESSED[$r]:-}" = "meeting" ]; then
    R_ICON="◆"
    R_LABEL="root #$r (depth 0) — meeting, waits for a person"
  elif [ "${PROCESSED[$r]:-}" = "tracker" ]; then
    R_ICON="◆"
    R_LABEL="root #$r (depth 0) — tracker, not run; its children are below"
  else
    R_ICON="⊘"
    R_LABEL="root #$r (depth 0) — filed but unprocessed"
  fi
  FOREST_OUTPUT+="  $R_ICON $R_LABEL"$'\n'

  # Walk this root's subtree (descendants whose ROOT_ID_MAP value == r, ordered by depth then id)
  for issue in "${CHAINED_ORDER[@]}"; do
    [ "$issue" = "$r" ] && continue
    [ "${ROOT_ID_MAP[$issue]}" != "$r" ] && continue
    D="${DEPTH_MAP[$issue]}"
    PAD=$(printf '%*s' $((D * 2)) '')
    SPAWN_INFO=$(jq -r ".spawned[] | select(.issue_number == $issue) | \"\(.spawned_by) \(.spawn_step) (\(.spawn_kind))\"" "$MANIFEST")
    ICON="✓"; [[ "$OPEN_LIST" != *" #$issue "* ]] || ICON="△"
    FOREST_OUTPUT+="  ${PAD}  $ICON #$issue (depth $D, $SPAWN_INFO)"$'\n'
  done

  for m in "${MEETINGS[@]:-}"; do   # meetings below this root; the root itself is labeled above
    [ -n "$m" ] && [ "$m" != "$r" ] && [ "${ROOT_ID_MAP[$m]}" = "$r" ] || continue
    FOREST_OUTPUT+="    ◆ #$m (depth ${DEPTH_MAP[$m]}) — meeting, waits for a person"$'\n'
  done

  # Show failed subtree members under their root
  for f in "${FAILED_AT[@]}"; do
    [ "${ROOT_ID_MAP[$f]}" != "$r" ] && continue
    D="${DEPTH_MAP[$f]}"
    PAD=$(printf '%*s' $((D * 2)) '')
    SPAWN_INFO=$(jq -r ".spawned[] | select(.issue_number == $f) | \"\(.spawned_by) \(.spawn_step) (\(.spawn_kind))\"" "$MANIFEST")
    [ "$f" = "$r" ] && continue   # already labeled above
    FOREST_OUTPUT+="  ${PAD}  ✗ #$f (depth $D, $SPAWN_INFO)"$'\n'
  done
done

# Per-root PASS/FAIL summary block
SUMMARY_BLOCK=""
for r in "${ROOT_ISSUES_SORTED[@]}"; do
  if [ -n "${FAIL_ROOTS[$r]:-}" ]; then
    FAILED_AT_THIS=""
    for f in "${FAILED_AT[@]}"; do
      if [ "${ROOT_ID_MAP[$f]}" = "$r" ]; then
        FAILED_AT_THIS="$f"
        break
      fi
    done
    SUMMARY_BLOCK+="  #$r: FAIL (verify FAIL at #$FAILED_AT_THIS — subtree halted)"$'\n'
  elif [ "${PROCESSED[$r]:-}" = "verified" ] || [[ "$OPEN_LIST" == *" #$r "* ]]; then
    # Count spawn processed in this root's subtree
    SPAWN_COUNT=0; OPEN_HERE=""
    for issue in "${CHAINED_ORDER[@]}"; do
      [ "${ROOT_ID_MAP[$issue]}" = "$r" ] || continue
      [[ "$OPEN_LIST" != *" #$issue "* ]] || OPEN_HERE="$OPEN_HERE #$issue"
      [ "$issue" = "$r" ] || SPAWN_COUNT=$((SPAWN_COUNT + 1))
    done
    if [ -n "$OPEN_HERE" ]; then SUMMARY_BLOCK+="  #$r: OPEN (went on; In-scope fixes left at$OPEN_HERE; $SPAWN_COUNT spawn processed)"$'\n'
    else SUMMARY_BLOCK+="  #$r: PASS ($SPAWN_COUNT spawn processed)"$'\n'; fi
  elif [ "${PROCESSED[$r]:-}" = "meeting" ]; then
    SUMMARY_BLOCK+="  #$r: MEETING (stopped at diagnosed, not a failure)"$'\n'
  elif [ "${PROCESSED[$r]:-}" = "tracker" ]; then
    SUMMARY_BLOCK+="  #$r: TRACKER (not run; its children ran in its place)"$'\n'
  else
    # Root not processed at all — likely skipped due to max-issues cap or not-OPEN
    SUMMARY_BLOCK+="  #$r: SKIPPED (max-issues cap or root not OPEN)"$'\n'
  fi
done

# Filed-only-not-chained list: scan manifest for spawns that never made it into CHAINED_ORDER
FILED_ONLY=""
TOTAL_SPAWNS=$(jq '.spawned | length' "$MANIFEST")
for i in $(seq 0 $((TOTAL_SPAWNS - 1))); do
  S_NUM=$(jq -r ".spawned[$i].issue_number" "$MANIFEST")
  in_chained=0
  for c in "${CHAINED_ORDER[@]}" "${MEETINGS[@]:-}"; do
    [ "$c" = "$S_NUM" ] && { in_chained=1; break; }
  done
  [ $in_chained -eq 1 ] && continue
  S_KIND=$(jq -r ".spawned[$i].spawn_kind" "$MANIFEST")
  S_ROOT=$(jq -r ".spawned[$i].root_id" "$MANIFEST")
  FILED_ONLY+="  ⊘ #$S_NUM (root_id=$S_ROOT, kind=$S_KIND) — filed but not chained (cap or ineligible)"$'\n'
done

cat <<EOF
✓ /idd-all-chain complete (${#PROCESSED[@]} issues processed, ${#FAIL_ROOTS[@]} root subtree FAILed)

Forest summary (traversal: $TRAVERSAL):

$FOREST_OUTPUT
Per-root PASS/FAIL:

$SUMMARY_BLOCK
EOF

[ -z "$OPEN_ROWS" ] || printf '%s\n' "In-scope fixes left open (verify FAIL with 0 Blocking; a run in a chain fixes Blocking findings only):" "" "$OPEN_ROWS"

if [ -n "$FILED_ONLY" ]; then
  cat <<EOF
Filed but not chained:

$FILED_ONLY
EOF
fi

if [ ${#MEETINGS[@]} -gt 0 ]; then   # the same next step /idd-all gives for a meeting (#384)
  echo "Meetings, waiting for a person (not part of the PR):"
  for m in "${MEETINGS[@]}"; do echo "  ◆ #$m — an attended /idd-plan #$m for a Meeting Plan, or /idd-close #$m"; done
fi

# Verify-gated terminal disposition (v2.65.0+ #102) — dispatch on $REVIEW_FLAG
# Build "Next" steps before the heredoc to avoid the ${VAR:-word} mutex pitfall
# that PR #109 verify (F1) caught and that #108 doctrine now governs.
if [ "${PR_URL:-none}" = none ]; then   # #384: no commit, so Phase 3 opened none
  VERIFY_LINE="Verify:         nothing was verified — the cluster branch has no commit"
  NEXT_STEPS="Next: nothing to merge; see the meetings and the failed roots above. The empty branch can go: git -C $CWD branch -D $CLUSTER_BRANCH"
elif [ "$PR_URL" = withheld ]; then   # #891: Phase 3 pushed nothing
  VERIFY_LINE="Verify:         a security vulnerability is open at $(git -C "$CWD" config --local --get-all "branch.$CLUSTER_BRANCH.iddwithheld" | tr '\n' ' ')— the branch is only in this clone"
  NEXT_STEPS=$(cat <<NEXT
Next:
  1. Read the findings and check the commits of $CLUSTER_BRANCH: do not push it before that
  2. Repair them on that branch and run /idd-verify on those issues
  3. When the commits may be public: git -C $CWD config --local --unset-all branch.$CLUSTER_BRANCH.iddwithheld, then push the branch and open the PR by hand
NEXT
)
elif [ -n "$OPEN_LIST" ]; then   # #891
  VERIFY_LINE="Verify:         not every issue passed — In-scope fixes are left open, see the rows above"
  NEXT_STEPS=$(cat <<NEXT
Next:
  1. Review PR $PR_URL. Correct the open rows on $CLUSTER_BRANCH and run /idd-verify on those issues, or accept the rows
  2. Merge (squash recommended — single review surface)
  3. /idd-close $REFS_LIST (per-issue closing summary required, no shortcut)
NEXT
)
elif [ -n "$REVIEW_FLAG" ]; then
  VERIFY_LINE="Verify:         verify-gated PASS across cluster — awaiting human acceptance (re-opened confirmation loop per --review)"
  NEXT_STEPS=$(cat <<NEXT
Next:
  1. Review PR $PR_URL (per --review opt-in)
  2. Merge after acceptance (squash recommended — single review surface)
  3. /idd-close $REFS_LIST (per-issue closing summary required, no shortcut)
NEXT
)
else
  VERIFY_LINE="Verify:         verify-gated PASS across cluster — cluster ready to merge"
  NEXT_STEPS=$(cat <<NEXT
Next:
  1. Merge $PR_URL (squash recommended — single review surface)
  2. /idd-close $REFS_LIST (per-issue closing summary required, no shortcut)
NEXT
)
fi

cat <<EOF
  Cluster branch: $CLUSTER_BRANCH
  Refs:           $REFS_LIST
  PR:             $PR_URL
  $VERIFY_LINE

$NEXT_STEPS
EOF
```

**STOP**。不 auto-merge,不 auto-close。Per-issue close summary 是 IDD 紀律核心,chain mode 不省略。

---

## Failure handling

### `print_abort_report()`

```bash
print_abort_report() {
  cat <<EOF

════════════════════════════════════════
✗ /idd-all-chain HALTED at #$CURRENT
════════════════════════════════════════

Successfully chained (commits preserved on $CLUSTER_BRANCH):
$(for i in "${CHAINED_ORDER[@]}"; do echo "  ✓ #$i"; done)

Failed:
  ✗ #$CURRENT — verify FAIL (phase=$PHASE)
    See verify findings: gh issue view $CURRENT --json comments

Skipped (still in queue when halt fired):
$(for i in "${QUEUE[@]}"; do echo "  ⊘ #$i"; done)

To recover:
  1. /idd-verify --pr <future-PR> to inspect FAIL details
  2. Fix the failing issue manually OR
  3. /idd-implement #$CURRENT --branch-override $CLUSTER_BRANCH to retry on cluster branch
  4. Re-run /idd-all-chain $CURRENT (creates new branch, leaves this one for cleanup) OR
  5. Discard cluster: gh pr close + git checkout --no-overwrite-ignore main + git branch -D $CLUSTER_BRANCH

Cluster branch is NOT auto-deleted. Investigate before discarding.
EOF
}
```

---

## Failure modes

| 情況 | 行為 |
|------|------|
| 0 root tokens passed | Phase 0.1 abort with usage hint |
| Any root issue not OPEN | Phase 0.3 abort, listing the offending root(s) |
| Diagnosis comment missing on any root + user picks `cancel` | Phase 0.4 clean halt (no branch/manifest yet) |
| Diagnosis comment missing on any root + user picks `run /idd-diagnose first` | Phase 0.4 clean halt + 提示 batch diagnose `/idd-diagnose #N #M ...` |
| Working tree dirty | Phase 0.5 abort, 提示 stash/commit |
| Not on default branch | Phase 0.5 abort, 提示 checkout default |
| Cluster branch already exists (N=1 single-root naming) | Phase 0.5 abort, 提示手動清理 |
| Cluster branch hash8 collision (N>1) | Phase 0.5 fallback to hash16; double collision → abort with cleanup hint |
| `/idd-all #M --in-chain` 沒在 cluster branch | sub-skill 自己 abort (Step 0.5 sanity check) |
| Chained verify FAIL (single root subtree) | Phase 2 halt that root's subtree only; other root subtrees continue; commits preserved; Phase 4 per-root FAIL/PASS report |
| Chained verify FAIL (the only root subtree) | Equivalent to halting the whole queue; commits preserved; Phase 4 report shows single root FAIL |
| Chained verify FAIL with 0 Blocking, only `In-scope fix` rows left to fix (#891) | The root goes on: the issue goes into the cluster PR as `needs-fix`, and the PR and the Phase 4 report say which rows are open. Not when the newest report cannot be read or is not about HEAD, a requirement is not met, or a row is `Needs decision`: that is a failed root |
| Chained verify FAIL with a security vulnerability among its Blocking or In-scope fix rows (#891) | A failed root, also with 0 Blocking. Phase 3 pushes nothing and opens no PR, also when other roots passed; the commits stay on the cluster branch in this clone and Phase 4 says how to go on |
| Chain depth > 3 (per root) | Spawn filed (sub-skill audit trail) but NOT enqueued, chain continues |
| Chain total issues > 10 | Same — filed only, not enqueued, chain continues |
| Chain total roots > 10 at Phase 0 (v2.71+, #119) | Phase 0.4.5 fail-fast refuse with anti-pattern A3 cite (no cluster branch / no manifest created) |
| Manifest helper invoked with 8 args under v2 helper | Helper exits 2 (usage error); sub-skill should pass 9th `root_id` arg |
| Manifest helper detects v1 schema on disk | Helper exits 1 (schema mismatch); migration hint printed |
| 開 cluster PR 失敗（`gh-egress.sh pr-create`：wrapper 拒絕或 gh 失敗） | Phase 3 abort, branch 已 push。wrapper 拒絕：改掉它指出的文字再跑；gh 失敗：手動開 PR |

---

## 鐵律

- **永不 auto-close**:per-issue close summary 是 IDD 核心紀律,chain mode 也要 user manual `/idd-close #N #M #K`
- **永不 auto-merge**:即使 chain verify all PASS,reviewer 看 cluster diff 是另一層 gate
- **Cluster branch 嚴格命名**:N=1 用 `idd/chain-<root>-<slug>`,N>1 用 `idd/chain-multi-<hash8>-<root1-slug>` — sub `/idd-all --in-chain` Step 0.5 sanity check 認這兩個 prefix,不符 abort。標題沒有英文字母或數字時 slug 是空的,名稱停在 `<root>` 或 `<hash8>`,後面沒有 `-`(#935)
- **Chain depth + max-issues 是 hard cap**:不可繞過;`max_depth=3` 對每 root subtree 獨立 apply,`max_issues=10` 是 global 總額;超過 cap 的 spawn 仍 file 但不 chain
- **Verify discipline 不省略**:每個 chained issue 跑完整 6-AI ensemble verify;single-root chain 失敗 halt 全 queue,multi-root chain 失敗只 halt 該 root's subtree 並繼續其他 root(D4 Option C)
- **DFS default, BFS opt-in**:default = DFS(rich subtree first,reviewer cognitive load 低);`--bfs` opt-in for fairness across roots
- **Schema v2 hard-break**:helper + chain shell 同 PR ship v2;v1 manifest on disk → fail-fast(不 silent migrate / silent overwrite)

## Auto-Update

Sub `/idd-all #M --in-chain` 內部 sub-skill 各自跑 idd-update,issue body Current Status 各自 sync 到 verified。Chain shell 不需額外 update。

## Next Step

`/idd-all-chain` 結束後 — user 接手:

```bash
# 1. Review PR
gh pr view <PR_URL>

# 2. Merge (squash recommended)
gh pr merge <PR_NUM> --squash

# 3. Per-issue close (cluster-PR mode of /idd-close)
/issue-driven-dev:idd-close #<ROOT> #<SPAWN_1> #<SPAWN_2> ...
```

Per `references/batch-and-cluster.md` cluster-PR close mode,each issue gets independent closing summary。

## See Also

- `references/spawn-manifest.md` — spawn manifest cross-skill contract
- `references/chain-flow.md` — chain shell algorithm contract
- `references/pr-flow.md` — `/idd-all` PR mode (chain mode 借用 4th tuple)
- `docs/design-patterns/default-dilemma.md` — why chain is separate skill
- `idd-all/SKILL.md` — single-issue baseline orchestrator (recursively called)
