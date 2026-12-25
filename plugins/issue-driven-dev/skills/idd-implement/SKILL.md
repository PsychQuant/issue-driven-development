---
name: idd-implement
user-invocable: false
description: |
  按照 diagnosis 的策略實作，嚴格控制 scope。
  只改 issue 要求的東西，每個 commit 引用 #NNN。
  支援 cluster-PR mode（v2.34.0+）：多個 #N 共用 1 feature branch + 1 PR（如 `#34 #36 #38 --pr`），每個 commit 用 `Refs #N` 紀律標示。
  Use when: diagnosis 確認後、開始寫 code 時。
  防止的失敗：scope creep — 改 #42 順手重構了三個不相關的檔案。
argument-hint: "#issue [#issue ...] [--pr | --no-pr] [--existing-work-checked] [--pr-by-caller] [--cwd /path/to/clone] [--spec-change <name>] [--with-skill <skill>] [--extra '<requirement>'] e.g. '#42 --with-skill perspective-writer --extra ''要 500–800 字''' or '#34 #36 #38 --pr' (cluster-PR mode) or '#43 --pr --cwd /path/to/other/repo' (cross-repo)"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(jq:*)
  - Bash(python3:*)
  - Read
  - Write
  - Edit
  - Glob
  - Grep
  - AskUserQuestion
  - TaskCreate
  - TaskUpdate
  - TaskList
---

# /implement — 紀律實作

> **Cloud session（#416）**：在 Claude Code 雲端 session（`CLAUDE_CODE_REMOTE=true`）裡，GitHub GraphQL 被封鎖：本 skill 的 `gh issue|pr|label|repo` porcelain 與 `gh auth status` 依 [`references/claude-code-remote-tools.md`](../../references/claude-code-remote-tools.md) 改走 REST（讀取用 `scripts/lib/gh-rest.sh`，issue 寫入仍經 `scripts/gh-egress.sh`）。

按 diagnosis 的策略寫 code，不多做也不少做。每個 checklist item 都有 TaskList 條目追蹤，`idd-close` 會強制驗收。

## 核心原則

> 每一行改動都必須能追溯到 #NNN。追溯不到的改動 → 開新 issue。
>
> **Strategy 上的每個 `- [ ]` 都是契約**——`idd-implement` 開始時進 TaskList，`idd-close` 會 refuse 關任何還有未勾項的 issue。

## Cross-repo invocation（v2.40.0+）

支援 `--cwd /path/to/local/clone` flag,讓 implement 在指定 local clone 上做 commit、checkout、push(不依賴 Claude Code session cwd)。Step 0 解析 `--cwd` 後,後續所有 `git`/`gh` 命令依 [`references/cross-repo-cwd.md`](../../references/cross-repo-cwd.md) 的 substitution rule 改寫:

- `git X` → `git -C "$CWD" X`(包含 fork detection、branch checkout、add、commit、push)
- `gh issue/pr/repo X` → `gh ... X -R "$GITHUB_REPO"`

**特別重要**:Phase 0.5 fork detection、Phase 5.5 PR 建立、Step 5 commit 都必須用 `git -C "$CWD"`,否則會 commit 到錯的 repo。完整 algorithm + 失敗模式見 reference 文件。

**本 skill 內所有 bash 範例為 cwd-only 寫法以保持可讀性,執行時請套用 substitution rule。**

## Cluster-PR mode（v2.34.0+）

`idd-implement #34 #36 #38 --pr` 觸發 cluster-PR mode：3 個 issue 共用 1 個 feature branch + 1 個 PR，但每個 commit 仍以 `Refs #N`（可多）紀律標示對應 issue。Strategy-level TaskList 從各 issue 的 diagnosis 聚合，scope guard 仍逐 issue 檢查。

完整契約見 [batch-and-cluster.md](../../references/batch-and-cluster.md)。Cluster-PR mode 強制 PR path:`--no-pr` 或 `pr_policy=never` 撞 cluster 時,Phase 0.5 印 explicit override notice(`→ cluster mode (N issues) → PR path enforced (overriding --no-pr / pr_policy=never)`,mirror fork detection 既有 pattern)後 proceed as PR mode — 不 abort、不 silent ignore。完整 resolution semantics 見 [pr-flow.md § Cluster mode override](../../references/pr-flow.md#cluster-mode-override)。Branch 命名 `idd/cluster-{slug}`,PR 標題前綴 `cluster:`。

實用情境：04/27 那種「7 個 issue 分成 Docs + Sanitizer-hardening 2 個 themed PR」的工作流。Single-issue 模式（`idd-implement #19`）行為不變。

**何時該 bundle vs 拆 atomic PR**：見 [batch-and-cluster.md § Cluster-PR eligibility](../../references/batch-and-cluster.md#cluster-pr-eligibility-when-to-bundle-vs-split) — same-file / same-skill / same-root-issue 才適合 bundle;只共用 parent label 通常太弱,review surface > 50 行就拆。

## Configuration

按 [config-protocol](../../references/config-protocol.md) 解析 target repo:

- `--repo owner/repo` flag → per-invocation override
- Walk-up `.claude/issue-driven-dev.local.json`(`scripts/find-idd-config.sh`:只找 cwd 所在 repo 自己的設定)
- Path / git predicates 自動匹配

**Group/predicate 行為**:`idd-implement` 操作既存 issue,只用 path/git 類 predicate。Group config 會 fall through 到 primary repo。

**PR vs Direct-commit path**:由 `--pr` / `--no-pr` flag、`pr_policy` config 欄位、與 fork detection 共同決定。完整 algorithm 見 [pr-flow](../../references/pr-flow.md)。Phase 0.5 會明確解析並印出選擇的 path。

## Execution

### Step 0: Bootstrap Stage Task List（強制)

**在動任何事之前**先用 `TaskCreate` 為這個 stage 建 stage-level todo list(與 Step 2.5 的 per-Strategy-item TaskList 不同層):

```
TaskCreate(name="resolve_pr_path", description="Phase 0.5: --pr/--no-pr flag → fork detection → pr_policy config → ask. 若 PR path: 建 feature branch")
TaskCreate(name="spec_preflight", description="Step 0.6 (#480): scripts/spec-change.py preflight，決定這張 issue 寫規格、宣告 no behaviour change、或是 third-party clone／擁有者不留規格；沒有規格目錄就建，linked worktree、要寫規格卻沒有 Spectra 時停下（references/spec-wrapper.md 第 1、2 步）")
TaskCreate(name="read_issue_and_diagnosis", description="gh issue view + 確認最新 diagnosis comment 的 Strategy")
TaskCreate(name="check_attachments", description="確認 .claude/.idd/attachments/issue-NNN/ 存在且 _manifest.json 涵蓋當下 issue attachment list;偵測新增 attachment 補 fetch。manifest 缺漏 → 警告並引導使用者重跑 idd-diagnose,不 auto-repair。依 rules/process-attachments.md。")
TaskCreate(name="draft_implementation_plan", description="依 Strategy 起草 Implementation Plan 並 comment 到 issue")
TaskCreate(name="bootstrap_strategy_tasklist", description="Step 2.5: Simple complexity → 為每個 - [ ] bullet 建 TaskCreate; SDD → 跳過(spectra-apply 管)")
TaskCreate(name="execute_tdd_loop", description="Step 3: pre-flight superpowers（check-plugin-presence.sh 三參數，缺席 fail-fast）→ 對每個 strategy item invoke superpowers:test-driven-development 完成 TDD 執行 → commit (#NNN) → TaskUpdate completed（#209 delegation）")
TaskCreate(name="scope_guard", description="實作中發現不相關問題 → 開新 issue,不混入本 #NNN")
TaskCreate(name="propose_corrections", description="Step 5.2 (#379): 實作證明 Diagnosis 的根因或已發表的敘述有錯 → Implementation Complete 加 ### Proposed Corrections（規則照 idd-verify Step 3.5；unattended 只列不做）；沒有就標 completed")
TaskCreate(name="spec_closeout", description="Step 4.5 (#480): 有 change 時照 references/spec-wrapper.md 第 5 步收尾：spectra-verify → spectra archive → 確認落在工作樹 → spec-change.py archive-settle → scrub-authors → commit → spec-change.py links / archived")
TaskCreate(name="sync_checklist_and_summary", description="Step 5: 把最終 checklist 狀態寫回 Implementation Complete comment")
TaskCreate(name="open_pr_if_pr_path", description="Phase 5.5: PR path 才執行 — git push + 開 PR（gh-egress.sh pr-create），body 帶 Refs #NNN")
TaskCreate(name="sister_bug_sweep", description="Step 5.7: review session log + reproduction trace, identify sister bugs / refactor opportunities / TODOs encountered; AskUserQuestion 3-option per canonical references/ic-r011-checkpoint.md; PATCH Implementation Complete comment with `### Sister Bugs Filed` audit trail (per IC_R011 #526)")
```

完成每一步立即 `TaskUpdate → completed`。**靜默完成 = 違規**。

**v2.32.0+ tagging 規則**：若 Implementation Plan / Implementation Complete comment 中要 @-tag reviewer 或 stakeholder，**必須**遵循 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md) 5 步協定（gh api → fuzzy match → AskUserQuestion fallback → @login 不用 display name → post 前 verify）。違反 = 通知錯人，不可逆。

> **兩層 task 的關係**:
> - **Stage-level TaskList(此 Step 0)** — 追蹤 idd-implement 本身的 6 個 execution steps
> - **Strategy-level TaskList(Step 2.5 Bootstrap)** — 追蹤具體改動清單的每個 checklist bullet
> 兩者並存。Stage-level 的 `execute_tdd_loop` 那一項,會持續等到 Strategy-level 所有 items 完成後才 mark 為 completed。

---

### Step 0.34: Tracker check（#357）

tracker（`--bundle-mode` 的 Epic、north-star roadmap）不 implement。對每個 `#N` 跑下面這一段；它不是以 0 結束就**立即停止**，把它印的那一行告訴使用者。判定只在 `scripts/tracker-check.py`。

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'   # 區塊自己帶值（#414）：換成這次的 issue 號與 repo，保留單引號
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" || exit 1
# exit 0 = not a tracker. 3 = a tracker. 1 = could not be read. Both stop, before the gate, the tree-lock and any branch.
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tracker-check.py" check --repo "$GITHUB_REPO" "$NUMBER" || { echo "Step 0.34: tracker-check exited $? for #$NUMBER — nothing was started"; exit 1; }
```

### Step 0.35: Actionability gate — 先於 tree-lock、建 branch、任何 egress（#316 第 3 輪）

在動任何有副作用的事（Step 0.4 tree-lock、Step 0.5 `git checkout -b`、Step 2 的 Implementation Plan comment）**之前**，先問「這張 issue 現在可不可以動」。第 2 輪把 gate 放在 Step 2.5，結果一張人為 park 的 issue 會先被建 branch、先被貼一則公開的 Implementation Plan，才被告知「停止實作」—— 對一個「人已決定先擱著」的 issue 產生不可撤回的外部寫入，正是 #316 要防的事。`idd-plan`（Step 1）與 `idd-all`（Phase 2）本來就在副作用之前；本 skill 對齊它們。契約：[`references/actionability-gate.md`](../../references/actionability-gate.md) §Consumer contract「gate SHALL precede any egress or branch creation」。

```bash
# cluster（#340）：這個區塊自己帶整份清單（#414），逐張判完才決定。換成這次的全部 issue 號（空白分隔，單張就一個）與 repo，保留單引號
ISSUES='<N …>'; GITHUB_REPO='<OWNER/REPO>'
LIST=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issues="$ISSUES" repo="$GITHUB_REPO") || exit 1   # 沒填、空的清單都在這裡停：迴圈跑零次不算判過
STOPPED=""
for NUMBER in $(printf '%s' "$LIST"); do
# 每一張在自己的 subshell 裡：一張查不到或被擋下，後面的照樣判完，理由一次印齊
(
# >>> gate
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
# <<< gate
[ "$VEXIT" = 0 ] && [ "$DIAG_TYPE" != meeting ]
) || STOPPED="${STOPPED:+$STOPPED }#$NUMBER"
done
if [ -n "$STOPPED" ]; then
    echo "Step 0.35: stopped by $STOPPED — nothing was started for any issue of this run (reasons above)"
    exit 1
fi
```

區塊以 1 結束 → **立即停止整個 run**，不進 Step 0.4 以後任何一步。cluster 裡只要有一張停下，就不為任何一張建 branch、貼 comment 或取 tree-lock，也不自行把那一張拿掉再跑剩下的；把停下的每一張與它的理由都告訴使用者，由使用者決定怎麼重跑（#340）。每一張停下的處置看它自己那行 `gate #N:`：`VEXIT=1` → 依 Step 2.5 的表**立即停止**（印 `$REASONS` 與原文）；沒有印出那一行的，是查詢失敗，理由在它的 `FATAL:` 行；`VEXIT=0` 且 `$DIAG_TYPE` 是 `meeting` → 依 Step 2.5 表的 meeting 列**立即停止**（#383，不建 branch）；每一張都是其餘的 `VEXIT=0`、區塊以 0 結束 → 繼續。

### Step 0.37: Existing-work check — 先於 tree-lock 與建 branch（#366）

被 `idd-all` 或 `idd-all-chain` 呼叫時，它們已經做過，會帶 `--existing-work-checked`，本步**整步略過**（否則同一張 issue 被問兩次）。**直接被呼叫**（使用者自己跑 `/idd-implement #N`）時，在 Step 0.4 取 tree-lock、Step 0.5 `git checkout -b` 之前先問「這張 issue 是否已有 PR 或 branch 在處理」。對每個 `#N`：

```bash
# 帶 --existing-work-checked 時不跑這個區塊。區塊自己帶值（#414）：換成這次的 issue 號（空白分隔）、repo 與工作目錄，保留單引號
ISSUES='<N …>'; GITHUB_REPO='<OWNER/REPO>'; CWD='<CWD>'
LIST=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issues="$ISSUES" repo="$GITHUB_REPO" dir="$CWD") || exit 1   # 沒填、空的清單都在這裡停：迴圈跑零次不算檢查過
for N in $(printf '%s' "$LIST"); do
  EW_JSON=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-existing-work.sh" --cwd "$CWD" "$GITHUB_REPO" "$N") || EW_JSON='{}'   # 不是空字串：jq 收到空輸入什麼都不印，verdict 會變成空的
  V=$(printf '%s' "$EW_JSON" | jq -r --arg n "$N" '.issues[$n].verdict // "unknown"')
  R=$(printf '%s' "$EW_JSON" | jq -r --arg n "$N" '.issues[$n].reason // "lookup produced no result"')
  echo "→ Existing work: #$N verdict=$V ${R:+($R)}"   # 一定要印 —— 模型只看得到 Bash 輸出
done
```

查詢只有一個實作（`scripts/check-existing-work.sh`，契約 [`references/pr-issue-matching.md`](../../references/pr-issue-matching.md)）；`verdict` 的處置與 `idd-all` Step 0.5.1 的表**相同**，不在此重寫：`blocked` 時 attended 問三選一（接著在該 PR 上做／用 `idd-verify #N --pr P` 驗證它／忽略），unattended 直接停止並印出 outcome（`existing PR #P`，E3 為 `already merged in PR #P -> /idd-close #N`）；`resume` 在該 branch 上繼續；`unknown` 印出並繼續。

### Step 0.4: Tree-lock acquire / asymmetric escalation（v2.85.0+, #183）

**在 Step 0.5 path resolution 之前**，先嘗試取得 shared working-tree lock：第一個 session 免費持有 main tree（direct-commit 零稅），後到的 session 偵測到 live holder 就**自己**移進一個獨立的 clone（#488）。沒有 session 需要預測未來或事後搬 tree（converged Option D，#183 discuss 2026-06-03）。

```bash
# The lock names this session and its process (#183, #680): --session-of takes both from what Claude Code sets and
# falls back to $PPID, the harness shell. Never $$, this shell's own pid: it is dead when the command returns, and
# the lock would hold nothing. Sub-agents of one session share the lock (Case A, worktree-isolation.md).
TREE_LOCK="${CLAUDE_PLUGIN_ROOT}/scripts/idd-tree-lock.sh"
bash "$TREE_LOCK" acquire --repo "$CWD" --session-of "$PPID"
LOCK_RC=$?
case "$LOCK_RC" in
  0) echo "→ tree lock acquired — solo on shared tree ($CWD), zero worktree tax" ;;
  3) # Another LIVE session holds the tree. Self-escalate into a standalone clone
     #    (#488; not a linked worktree: Spectra there writes into the main tree) —
     #    do NOT wait for the holder (idle != done; isolate now). The helper's own
     #    lines (what it made, the `config:` line) stay visible on stderr.
     echo "→ tree held by a live session → escalating to a standalone clone"
     WT=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" create "$NUMBER" --repo-root "$CWD" | tail -1)
     if [ -n "$WT" ] && [ -d "$WT" ]; then
       CWD="$WT"   # all later git -C "$CWD" plumbing now routes to the clone
       echo "→ working in $CWD (a clone of its own, on origin's default branch; its commits reach the main folder through origin)"
     else
       echo "⚠ clone escalation failed — proceeding on shared tree (collision risk; review carefully)"
     fi
     ;;
  4) # Lock infra unwritable → FAIL OPEN. The lock is a convenience; the
     #    correctness backstop is the #184 merge-completeness gate. Never block work.
     echo "⚠ tree-lock dir unwritable — proceeding on main tree without isolation (fail-open)" ;;
  *) echo "⚠ tree-lock acquire returned $LOCK_RC — proceeding on main tree (fail-open)" ;;
esac
```

> **Asymmetric, never predictive**：first-comer 持 tree（exit 0），later-comer 偵測 live holder（exit 3）自己隔離。Lock 只回答「此 tree 還有別的 live session 嗎？」用 PID liveness 判定，**永不**問「holder 做完了嗎？」（這次 ai_martech incident 的 watcher 證明 process-quiet ≠ session-done）。Stale lock（dead holder）由 helper 在 acquire 時自動 reclaim。
>
> **Fail-open 紀律（exit 4 / 其他）**：lock infra 壞掉**不擋工作** —— 留在 main tree + 印 visible warning 繼續。Lock 是便利層，正確性的兜底是 #184 merge-completeness gate。
>
> **Release**：lock 在 `idd-close` 釋放（見該 skill）；session 異常結束留下的 stale lock 由下一個 starter 的 acquire 自動 reclaim。

完整契約見 [`references/worktree-isolation.md`](../../references/worktree-isolation.md) § Tree-lock。

> **在 clone 裡（#488）**：之後每一步都在 `$CWD` 做，Spectra 的指令先 `cd "$CWD"` 再下（它沒有目錄選項）。clone 從 origin 的預設 branch 開始，主資料夾還沒 push 的 commit 不在裡面。helper 印的 `config:` 那一行說明主資料夾的設定檔有沒有帶過去。clone 的內容、`ci` 的條件與結束碼見 [`references/worktree-isolation.md`](../../references/worktree-isolation.md) § Standalone clone。

### Step 0.5: Resolve PR vs Direct-commit Path

完整 resolution algorithm 見 [references/pr-flow.md](../../references/pr-flow.md)。簡述:

```
0. Cluster mode (≥2 #N args)     → pre-empts entire table; PR path forced
                                    (see pr-flow.md § Cluster mode override)
1. --pr flag                     → PR path
2. --no-pr flag                  → direct-commit path
3. gh repo view --json isFork    → 若 true,強制 PR path(無法 push 到 upstream)
4. config.pr_policy = "always"   → PR path
5. config.pr_policy = "never"    → direct-commit path
6. config.pr_policy = "ask" / 缺省 → AskUserQuestion(同 conversation 內 cache 答案)
```

```bash
# 1. Parse flag + count DISTINCT well-formed issue args (cluster mode = ≥2 #N)
#
# v2.70.0+ #100 Finding 2 — glob hardening:
#   - Previous glob `\#[0-9]*` matched any `#<digit><anything>` including
#     malformed tokens like `#42abc` (the `*` absorbed the trailing letters)
#   - Duplicate args like `#34 #34` over-counted as 2, tripping CLUSTER_MODE
#     on a single distinct issue
#   - Strict regex `^#[0-9]+$` (matching batch-and-cluster.md documented form)
#     + associative-array dedup closes both issues
PR_FLAG=""  # "pr" / "no-pr" / ""
declare -A SEEN_ISSUES=()
ISSUE_COUNT=0
for arg in "$@"; do
    case "$arg" in
        --pr)     PR_FLAG="pr" ;;
        --no-pr)  PR_FLAG="no-pr" ;;
        \#*)
            # Strict integer check + dedup (v2.70.0+ #100)
            arg_num="${arg#\#}"
            if [[ "$arg_num" =~ ^[0-9]+$ ]] && [ -z "${SEEN_ISSUES[$arg_num]:-}" ]; then
                SEEN_ISSUES[$arg_num]=1
                ISSUE_COUNT=$((ISSUE_COUNT + 1))
            fi
            ;;
    esac
done
CLUSTER_MODE="false"
[ "$ISSUE_COUNT" -ge 2 ] && CLUSTER_MODE="true"

# 2. Fork check
IS_FORK=$(gh repo view "$GITHUB_REPO" --json isFork -q .isFork 2>/dev/null || echo "false")

# 3. Config policy
PR_POLICY=$(jq -r '.pr_policy // "ask"' "$CONFIG_PATH" 2>/dev/null || echo "ask")

# 4. Resolve (cluster mode is a precondition that pre-empts the table; see pr-flow.md § Cluster mode override)
if [ "$CLUSTER_MODE" = "true" ]; then
    PATH_CHOICE="pr"
    # If --no-pr or pr_policy=never collides, print explicit override notice (mirror fork detection)
    OVERRIDE_SRC=""
    [ "$PR_FLAG" = "no-pr" ] && OVERRIDE_SRC="--no-pr"
    [ "$PR_POLICY" = "never" ] && OVERRIDE_SRC="${OVERRIDE_SRC:+$OVERRIDE_SRC / }pr_policy=never"
    if [ -n "$OVERRIDE_SRC" ]; then
        echo "→ cluster mode ($ISSUE_COUNT issues) → PR path enforced (overriding $OVERRIDE_SRC)"
    fi
    # If fork ALSO detected, print fork notice too (both pre-emptions independently force PR)
    [ "$IS_FORK" = "true" ] && echo "→ Repo is a fork; PR path enforced."
elif [ "$PR_FLAG" = "pr" ]; then
    PATH_CHOICE="pr"
elif [ "$PR_FLAG" = "no-pr" ]; then
    PATH_CHOICE="no-pr"
elif [ "$IS_FORK" = "true" ]; then
    PATH_CHOICE="pr"
    echo "→ Repo is a fork; PR path enforced."
elif [ "$PR_POLICY" = "always" ]; then
    PATH_CHOICE="pr"
elif [ "$PR_POLICY" = "never" ]; then
    PATH_CHOICE="no-pr"
else
    # ask via AskUserQuestion
    PATH_CHOICE=$(ask_user "Open a PR for #$NUMBER?" \
        "PR path (feature branch + push + pull request)" \
        "Direct-commit path (commit to current branch, no PR)")
fi

echo "→ Path: $PATH_CHOICE"
```

#### If PR path: create feature branch

Pre-conditions:
- Working tree clean
- On default branch

```bash
# #656: the block stops by itself; it does not rely on an abort defined somewhere else
abort() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }
# Skip if already on the expected feature branch (re-running idd-implement after verify findings)
EXPECTED="idd/${NUMBER}-${SLUG}"
CURRENT=$(git branch --show-current)

if [ "$CURRENT" = "$EXPECTED" ]; then
    echo "→ Already on $EXPECTED, continuing."
elif [[ "$CURRENT" =~ ^idd/${NUMBER}(-|$) ]]; then
    # Slug-agnostic worktree-branch acceptance (idd-worktree.sh create #N):
    # git forbids two worktrees on the default branch, so a helper-created
    # worktree is necessarily already on idd/<N>-<slug>. Accept any slug after
    # idd/<N>- (and bare idd/<N>) for THIS issue — same outcome as the EXPECTED
    # path above, bypassing the default-branch precondition.
    echo "→ On worktree feature branch $CURRENT (idd-worktree.sh), continuing."
elif [ "$CURRENT" = "$DEFAULT_BRANCH" ]; then
    git checkout --no-overwrite-ignore -b "$EXPECTED" || abort "Could not make $EXPECTED (git's reason is above)."
else
    abort "PR path requires starting from $DEFAULT_BRANCH (currently on $CURRENT)."
fi
```

If branch already exists from a prior aborted run: AskUserQuestion (checkout / `${EXPECTED}-2` suffix / abort).

> **Concurrent-session isolation (#947)**: the `abort` branch above is the floor — it refuses rather than yanking when the tree is on another branch. A session that needs a folder of its own works in a **standalone clone** (`scripts/idd-clone.py create <N>`, the one Step 0.4 makes when the tree lock is held; set `CWD` to it), not in a git linked worktree: the spec preflight of Step 0.6 stops there (#480, #839). And **never** manually `git stash` / `git checkout` a shared tree that may hold another session's WIP to "make room" — that is the silent-data-loss path reproduced in #941↔#942 (the yank was an agentic manual action, not this documented flow). Full rule: [`references/pr-flow.md`](../../references/pr-flow.md) → "Concurrent-session isolation".

> **Worktree-branch acceptance（v2.75.0+, #167）**：當 `idd-implement #N --cwd <worktree>` 跑在 `idd-worktree.sh create N` 建出的 worktree 上時，`git branch --show-current` 已是 `idd/<N>-<slug>`（git 不允許兩個 worktree 共用 default branch）。上面 `^idd/${NUMBER}(-|$)` 那條 clause 是 **slug-agnostic** 的：任何 `idd/<N>-` 後綴（或裸 `idd/<N>`）都接受為 feature branch，跳過建 branch 與 default-branch 前置檢查。不同 issue 號的 branch（如實作 #167 時落在 `idd/999-*`）不匹配，照原 resolution 走。 接受 branch 不代表走得完（#839）：repo 留規格而且帳號有寫入權時，Step 0.6 的 spec preflight 在 linked worktree 裡回 `linked-worktree` 並停下；`idd-worktree.sh` 的 worktree 只適用 [`references/worktree-isolation.md`](../../references/worktree-isolation.md) § Linked worktree 還適用於哪些工作 列的三種情形，其他情形用獨立 clone。

> 注意：這條 clause **不限定** `--cwd`/worktree 情境 —— 任何工作目錄(含主 tree)只要 current branch 是 `idd/<N>-*` 就接受。這是**刻意的**，與上面既有的 exact-`$EXPECTED` resume clause 一致(re-run idd-implement after verify findings 時也是在 feature branch 上直接續做、非 default branch)。代價是 stale same-issue branch 也會被接受續用，符合「同一 issue 的 work 在自己 branch 上續做」的語意。

契約見 [`references/worktree-isolation.md`](../../references/worktree-isolation.md)。

#### If direct-commit path: print notice, stay on current branch

```bash
echo "→ Direct-commit path: committing to $CURRENT, no PR will be opened."
```

No branch operations. Whatever branch the user is on, commits land there.

---

### Step 0.6: Spec preflight（#480）

每一張實作的 issue 都要留下規格改動，或一個宣告過的豁免。照 [`references/spec-wrapper.md`](../../references/spec-wrapper.md) 第 1、2 步做，**在建立任何 artifact 或 commit 之前**：

1. 跑 `spec-change.py" preflight`（指令在契約第 1 步）。`init-openspec`、`install-spectra` → 先決定這張 issue 留下什麼（下一項，#544）：不必寫規格就宣告豁免、往下走；要寫規格時，`init-openspec` 照契約第 1 步的「建立規格目錄」由本 skill 建好（#503），`install-spectra` 而且印了 `→ spectra install: ask` 照契約第 1 步的安裝問一次，之後重跑 preflight 回 `ready` 才往下，其他的 `install-spectra` 停下。`linked-worktree`、`error`、印了 `✗ spec preflight:` 或 `✗ spectra install:` → 停下，把 `message` 轉給使用者，不往下走。`third-party`、`declined` → 照本 skill 原本的流程做，Implementation Complete 寫 `**Spec**: third-party clone` 或 `**Spec**: declined by the repository owner`。
2. 決定這張 issue 留下什麼（契約第 2 步）：會改變行為就寫規格（change 名稱 `idd-<N>-<slug>`）；不會，而且屬於契約列的四種之一，就宣告 `**Spec**: no behaviour change`。
3. 把決定寫進 Step 2 的 Implementation Plan 留言（一行 `**Spec plan**: change <名稱>`、`**Spec plan**: no behaviour change (<a|b|c|d>)`、`**Spec plan**: third-party clone` 或 `**Spec plan**: declined by the repository owner`），之後的步驟從那一行讀，不靠 shell 變數。

**在 Step 2 貼任何留言或 propose 之前**，跑契約第 3 步開頭那段（`spec-change.py" plan`）：這張 issue 有開著的 `idd-<N>-` change 時，只有最新的 Implementation Plan 寫著 `**Spec plan**: change <同名>` 才沿用它（不再 propose）；`proposed`、沒有 plan 點名它、或最新的 plan 點名別的 change → 停下，告訴人要繼續就重跑 `/idd-plan`（它先問要丟掉這個 change，還是先貼出它的內容，#497；再呈現 Implementation Plan 給人核准，貼出來看過、核准後 plan 行才寫上這個 change）；清單讀不到 → 停下，先修好再跑。在這裡停下時（#500）：Step 0.5 剛建、還沒有 commit 的 branch，切回原 branch 後 `git -C "$CWD" branch -d` 刪掉（有 commit 就留著、回報名稱）；Step 0.4 的 lock 用 `bash "${CLAUDE_PLUGIN_ROOT}/scripts/idd-tree-lock.sh" release --repo "$CWD" --id <acquire 時的 id>` 釋放。順序不能反過來：Step 2 自己貼的 plan 會成為「最新的 plan」，蓋掉還沒核准的那一則。

Diagnosis 的 Complexity 是 Plan、這張 issue 沒有開著的 change、而且是有人直接呼叫 `/idd-implement`（不是從 `idd-plan` 或 `idd-all` 來；preflight 回 `third-party`、`declined` 時也一樣）：attended 先用 AskUserQuestion 問要不要改走 `/idd-plan`，選 abort 就停，不 propose；unattended 照契約的輕量形式往下。這個問題要在 propose 之前問（verify 第 4 輪：放在 Step 2.5 時，propose 已經做完了）。

verify 之後回來做修正時（這張 issue 已經有封存了的 change），修正若新增或修改 requirement，照契約第 7 步另建 `idd-<N>-fix<k>`；只是補測試時不建 change。宣告 `no behaviour change` 被 verify 否決時，照契約第 7 步建這張 issue 的第一個 change。Blocking 屬於輸入處理類（解析器、產生器、文字轉換、序列化）時，回 verify 之前還要通過契約第 7 步的隨機測試（#642）。

### Step 1: 讀取 Issue + Diagnosis

```bash
gh issue view $NUMBER --repo $GITHUB_REPO --json title,body,labels
```

回顧對話中的 diagnosis report，確認 strategy。

### Step 1.2: 檢查 Attachment(下游)

依 [`rules/process-attachments.md`](../../rules/process-attachments.md):

```bash
# #325: 帶上已解析好的 $CWD 與 $GITHUB_REPO,manifest 才是在 target clone 裡找、對 target repo 比對
IDD_CALLER=idd-implement bash "${CLAUDE_PLUGIN_ROOT}/scripts/process-attachments.sh" check "$NUMBER" --cwd "${CWD:-$PWD}" --repo "$GITHUB_REPO"
```

Exit code:
- `0` — manifest up-to-date,可繼續實作
- `1` — manifest missing 或 issue 有新 attachment 未抓 → **不 auto-repair**,警告使用者重跑 `/idd-diagnose #$NUMBER`。stderr 說「never uploaded」的是只存在別台機器的檔案(#420),重跑也拿不到,照實轉告
- `2` — gh/jq fetch 失敗(#186)或 manifest 損毀/格式錯(0-byte / 非 JSON object / 缺 `files` array,#189)→ 資料層失敗,重跑 `/idd-diagnose #$NUMBER` 重建 manifest

下游 skill 看到 exit 1 時:**warn 但不 abort**(讓使用者決定要不要先 refresh 再 implement)。實作期引用 attachment 一律用 repo 相對 path(`.claude/.idd/attachments/issue-NNN/檔名`),不重複 paste 全文。

### Step 1.5: Resolve Extra Requirements

合併三個來源的「額外要求」，記錄成 `EXTRA_REQUIREMENTS` 字典供 Step 2 / Step 3 使用：

| 來源 | 範例 | 用途 |
|------|------|------|
| `--with-skill <name>` flag | `--with-skill perspective-writer` | Step 3 的 GREEN 階段呼叫該 skill 而非直接 Edit |
| `--extra "<text>"` flag | `--extra '500–800 字、避免 em dash'` | 自由文字額外約束，寫入 Implementation Plan |
| Diagnosis Strategy 中的「透過 X」/「via X」/「使用 X-skill」模式 | Strategy item: "新增 news_release.md（**透過 perspective-writer 撰寫**）" | 自動偵測，避免使用者每次都要重打 flag |

```python
# Pseudocode
extra_requirements = {
    "with_skill": parse_flag("--with-skill") or detect_in_diagnosis("透過|via|使用 (\S+)\s*skill"),
    "extra_text": parse_flag("--extra"),
}
```

#### 行為差異

| `with_skill` 是否設定 | Step 3 GREEN 行為 |
|----------------------|-------------------|
| 未設定 | 直接 Edit / Write 完成該 strategy item |
| 已設定 | 在 GREEN 階段 `Skill(skill="<name>", args="<strategy item description + extra_text>")`；該 skill 完成寫檔後，idd-implement 接手 commit + checklist |

#### 鐵律

- **不可靜默忽略 extra requirements**：若 `--with-skill` 設了但 GREEN 階段沒呼叫該 skill，視為違規 — Step 5 checklist sync 時必須能驗證 sub-skill 確實有跑（看 Skill 工具呼叫 log 或檔案內容對比）
- **Diagnosis 自動偵測優先級低於 explicit flag**：若 flag 給 perspective-writer 但 diagnosis 沒提，仍要跑；若 flag 沒給但 diagnosis 寫了「透過 X」，視同 flag 給了
- **Spectra 路徑（SDD-warranted complexity）忽略 `--with-skill`**：spectra-apply 自己有 sub-skill orchestration，不疊兩層

#### 為什麼要這個 flag

idd-implement 是 **orchestration**（issue tracking、plan、checklist、body sync），具體「**怎麼**寫」是另一件事。當 deliverable 是 prose（新聞稿、論文段落、信件）時，呼叫 perspective-writer 套用 voice 模型 + anti-pattern 檢查，比直接 Edit 寫得更穩。當 deliverable 是 code 時通常不用 sub-skill；但若 issue 要求「跟 X-skill 的測試模式一致」，flag 也派上用場。

歷史脈絡：`kiki830621/collaboration_gukai#4` 第一次出現「idd-implement × perspective-writer」整合需求時，當下用 free-form Implementation Plan bullet 寫「透過 perspective-writer 撰寫」hack 過去；但 skill 沒明文支援，沒辦法在 checklist 階段驗證 sub-skill 有跑。本 flag 把這個整合升格為 first-class feature。

---

### Step 2: 列出變更清單並 comment 到 issue

> **要寫規格時（Step 0.6 決定 `change`，#480）**：plan 行要在 propose 之前就在 issue 上，中途斷掉的 run 重跑時，契約第 3 步才找得到點名這個 change 的 plan。誰貼 plan、要不要 propose，只有下面三種：
>
> - 本 skill 自己貼 plan、change 不存在 → 先貼下面的 Implementation Plan（含剛好一行 `**Spec plan**: change <名稱>`），再 `Skill(skill="spectra-propose", args="<change 名稱>：<需求>。輕量形式：不做 discuss、不寫 design。…")`，args 的寫法照契約第 3 步（寫得出檢查的 requirement 有 Example、測試帶標記；寫不出的不寫 Example，只寫一行 `No executable check:` 加理由；無人值守時附上那一段 UNATTENDED MODE）。呼叫之前照契約第 1 步的「呼叫 Spectra 的 skill」選跑法：session 沒有這個 skill、或 run 在另一個 clone 時照它的內文做，不停下（#560）。
> - issue 上已有核准過的 plan（從 `idd-plan` 來或之後直接呼叫；下面那段印 `"approved_plan": true`，#500）→ 不另貼 plan，照它的 plan 行做：`change <名稱>` 就用這個名稱以輕量形式 propose（args 同上一項），`no-behaviour-change`、`third-party-clone`、`declined` 不 propose。args 的 `--spec-change <名稱>` 設成 `SPEC_CHANGE`；那段的結束碼不是 0（含不同名的 `mismatch`）就停下，不貼、不 propose。
> - change 已經開著（上次 propose 之後中斷，且最新的 plan 寫著同名的 `change`）→ 不再 propose，直接用它。
>
> ```bash
> C_JSON=$(mktemp); gh api "repos/$GITHUB_REPO/issues/$NUMBER/comments" --paginate > "$C_JSON" \
>   && python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" plan --comments "$C_JSON" ${SPEC_CHANGE:+--spec-change} ${SPEC_CHANGE:+"$SPEC_CHANGE"} --authors writers-or-operator; echo "→ plan lookup: exit $?"; rm -f "$C_JSON"
> ```
>
> 三種都一樣：在任何 commit 之前，照契約第 3 步跑 `spec-change.py scrub-authors --cwd "$CWD"`，拿掉 Spectra 寫進 change metadata 的作者 email（#611）。
>
> 讀 tasks 之前先跑 `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" tasks --cwd "$CWD" --change <名稱>`（#658）：`spectra-propose` 結束時會 park 這個 change，`tasks.md` 不在工作樹，這個指令先 unpark 再讀。印 `"status": "ok"` 才用它的 `tasks` 改寫清單或貼 Spec tasks；其他結果就停下回報，不改也不貼留言。`unparked` 是 `true` 時再跑一次 `scrub-authors`。
>
> propose 之後（或沿用開著的 change 時），change 的 tasks 寫到哪裡，看最新那則 plan 的標題，只有下面兩種。標題看上面那段印的 `heading`（剛貼過 plan 就先重跑那段），不自己讀留言挑：`spec-change.py plan` 讀的就是有寫入權的帳號（`OWNER`、`MEMBER`、`COLLABORATOR`）或執行這次流程的帳號貼的最新那則 plan（#499、#510、#840）：
>
> - 標題是 `## Implementation Plan (Plan tier)`（`idd-plan` 貼、人核准過的那一則）→ 本 skill 不改這則留言。另貼一則留言，第一行 `## Spec tasks (change <名稱>)`，之後照 `tasks.md` 的順序每個 task 一行，不帶 checkbox（進度記在 `tasks.md`）；有寫入權的帳號或執行這次流程的帳號（上面那段用的同一條規則，#840）已經貼過這個標題的留言就不再貼，其他帳號貼的不算。貼法同下面的 Implementation Plan（經 `gh-egress.sh`）。
> - 其他標題（本 skill 自己貼的 `## Implementation Plan`）→ 把那則留言的清單改成這個 change 的 tasks（照 `tasks.md` 的順序；那則留言是上面那段印的 `comment_id`，不另找同名的留言），`**Spec plan**:` 那一行原樣保留，不加第二行。
>
> 宣告 `no behaviour change` 時照下面原本的寫法，加一行 `**Spec plan**: no behaviour change (<a|b|c|d>)`。

根據 diagnosis 的 strategy 與 Step 1.5 的 `EXTRA_REQUIREMENTS`，列出具體要改的檔案：

```markdown
## Implementation Plan

- [ ] 修改 src/foo.ts — {改什麼}
- [ ] 修改 src/bar.ts — {改什麼}
- [ ] 新增 tests/foo.test.ts — {測什麼}

### Extra Requirements (if any)
- **With-skill**: `/perspective-writer` （GREEN 階段呼叫，不直接 Edit）
- **Extra**: 500–800 字繁體中文；避免 em dash；套用 Decision guardrails (#42 issue body)
```

**鐵律**：
- 若 Step 1.5 解出 `with_skill` 或 `extra_text` 不為空，**必須**寫到 `### Extra Requirements` 段落 — 不寫 = Step 5 sync 時無法驗證
- 若兩者皆空，整個 `### Extra Requirements` 段可省略

**Scope check**: 清單裡的每一項都能對應到 issue 的某個要求？
- 對應不上 → 移除，或開新 issue
- Issue 的要求沒被覆蓋 → 補上

**Comment 到 issue**（留下實作計畫的紀錄）：

```bash
# （#226）egress 經 gh-egress.sh 派送：$SCRUB_LEVEL 依 rules/privacy-scrubbing.md 解析
# （third-party=enforce / own-public=warn / private=light），派送前先跑 LLM 隱私自審；
# 有 @mention 時另帶 --mention-attested（rules/tagging-collaborators.md 5-step 後）。
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" comment $NUMBER --repo $GITHUB_REPO --body "$IMPLEMENTATION_PLAN" --scrub-attested "$SCRUB_LEVEL"
```

### Step 2.5: Bootstrap TodoList（non-Spectra case）

> **有 change 時只略過 TaskList 的建立（#480）**：進度記在 change 的 `tasks.md`，由 `spectra-apply` 勾選。下面的分流表照常看（verify 第 4 輪：舊寫法連分流一起跳過）；直接呼叫 `/idd-implement` 處理 Plan issue 時，要不要改走 `/idd-plan` 已在 Step 0.6 問過。

**判斷 Complexity routing**：讀最新 `## Diagnosis` comment 的 `### Complexity` 欄位（v2.36.0+ 三路；v2.50+ 加 Layer V variant）。**tier 抽取與 actionability 判定都不在此處自行寫 parser**，改呼叫 [`references/actionability-gate.md`](../../references/actionability-gate.md) 契約下的共用實作：

**gate 已於 Step 0.35 執行**（第 3 輪，verify #318：gate 必須先於建 branch 與任何 egress），但**跨 Bash 區塊 shell 變數不保證存活**（與 idd-all Phase 3b.1 同一條規則），而本 step 與 Step 0.35 之間隔著 tree-lock、`git checkout -b` 與一次 egress。所以本 step **不消費**那些變數：它把 Step 0.35 裡 `>>> gate` 到 `<<< gate` 的那一段**原樣重跑一次**（唯讀判定、冪等、無副作用），路由只看**這裡**印出的那行 `gate #N:`；cluster 時對每個 `#N` 各跑一次、各看各的那一行，有任何一張要停就停整個 cluster。不得改用私有 regex、不得從別處推 tier。第 4 輪把重跑寫成一行 `echo` 加行尾註解 —— fenced block 跑完 `$VEXIT` 仍是空的，路由表沒有任何一列對得上（verify #318 round 4）；下面這段與 Step 0.35 的那一段**逐字相同**：測試把四份 gate 區塊（本檔兩份、idd-plan、idd-all）抽出來**逐位元組比對**，並斷言區塊外沒有任何 verdict 呼叫或 gate 變數賦值 —— 改一處就要改四處（單一 script 是 #370）。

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

helper 只取開頭的 tier：` via <來源>` 後綴（例如 `Plan via Layer V`）、同行理由、markdown 裝飾都不影響，本 skill 拿到的 `$TIER` 已是 canonical tier — 對應 spec Requirement: Routing parsers SHALL recognize Plan via Layer V verdict。

Routing **先看 `$VEXIT`**（gate 判定），`0` 才依 `$TIER` 決定行為；**`VEXIT=0` 且 `$DIAG_TYPE` 是 `meeting` 時走第一列**（#383）。tier 只有四個：

| `VEXIT` · `CEXIT` · `TIER` | 行為 |
|-----------|------|
| `TYPE=meeting` · `VEXIT=0` | 🛑 **停止實作（meeting）** — 印出「#N 是 type=meeting：meeting 不走 implement（meeting-issue-type 規格）。下一步：`/idd-plan #N` 寫 Meeting Plan（選填），或 `/idd-close #N`（沒有 plan 時 close gate 退回 Diagnosis 的 Phase C）」。這**不是**資料錯誤，Diagnosis 不必修；不建 branch、不 commit。機器行印 `TYPE=meeting` 但 `VEXIT=1`（被擱置或被擋）時照下面對應的列停止，並加一行「meeting 不走 implement」——那些列本來就不給 lifecycle 命令（#383 verify r1）。沒有受信任 Diagnosis 的 issue 印的是 `TYPE=none`，認不出是不是 meeting，照 `complexity-missing` 那列處理；不要另外從 label 或本文判斷 type（#383 verify r5） |
| `0` · `0` · `Simple` | ✅ 本 step 啟動 TaskList 追蹤每個 checklist item |
| `0` · `0` · `Plan`（原值可能是 `Plan via Layer V`）| ✅ 同 Simple — TaskList 啟動。**注意**：使用者通常透過 `/idd-plan #NNN` 呼叫進來，approval gate 已在 idd-plan 處理完，本 skill 直接走 TDD loop。若使用者直接呼叫 `/idd-implement` 而 Complexity=Plan，「要不要改走 `/idd-plan #NNN`」在 attended、直接呼叫、沒有開著的 change 時已在 Step 0.6、propose 之前問過；unattended 或由 `idd-all` 呼叫時不問（#480；選 continue 才會走到這裡），這裡不再問。`Plan via Layer V` 同樣行為(routing 一致),只是 verdict 標記提示這是 Layer V 觸發 |
| `0` · `0` · `Spectra` | ⏭ 跳過本 step（由 `spectra-apply` 管 `openspec/changes/<name>/tasks.md`）；`idd-all` Step 3b.0 把 third-party clone 轉來時沒有 apply，照 Simple 建 TaskList |
| `0` · `0` · `SDD-warranted` (legacy alias) | ⏭ 跳過本 step — 視同 `Spectra` 處理（v2.36.0+ backward compat）|
| `VEXIT=1` · `$REASONS` 含 `complexity-deferral-marker`（如 `Simple when triggered`）或 `parking-lot-label` | 🛑 **停止實作（parked）** — 印出 `$REASONS` 與原文（`$COMPLEXITY_ERR` 的 `deferral-marker: <原值>`，或 label 名）。這是**合法的延期狀態，不是資料錯誤**；要動它，先由人移除 label 或重新 diagnose。**禁止**截斷成 tier 前綴、**禁止**降級成 `Simple` / `Plan` 或任何其他 tier、**禁止**沿用舊的「不確定就當 Simple」預設 |
| `VEXIT=1` · `$REASONS` 含 `blocking-nonempty` | 🛑 **停止實作（blocked）** — 印出 `$BLOCK_LINE`；等 blocker 解除（`idd-update` 清 `### Blocking`）|
| `VEXIT=1` · `complexity-unparseable`（值不以 tier 開頭）| 🛑 **停止實作** — 印出 `$COMPLEXITY_ERR` 的 `unparseable-complexity: <原值>`，要求 user 修正 Diagnosis（這才是資料錯誤）|
| `VEXIT=1` · `complexity-missing`（無 `### Complexity` 區段，含完全沒有 `## Diagnosis` comment）| 🛑 **停止實作** — 印出 `missing-complexity`，提示先跑 `/idd-diagnose #$NUMBER` 判定 complexity。同樣不得代 user 挑一個 tier |

> **為何不在此處自己解析（#298 → #316）**：本段原本規定就地取 `### Complexity` 標題底下那一行的原文，再以 ` via ` 分隔符切出前半當 canonical tier。那個做法對 `Simple when triggered` 這類**帶延期修飾語**的值會**成功產出**一個非 tier 字串——它對不上任何 routing 列，卻也不是「解析失敗」，只能落進舊表最後一列的 catch-all `_(missing / unclear)_ → 預設當 Simple`，把一個被人裁決延期的 issue 直接送進 TDD loop。「不確定就當 Simple」在 tier 已被寫壞時不是保守，是**代 user 挑了一個 tier**——契約明文禁止截斷、禁止降級、禁止靜默，所以該列已改為上表的 `3` / `4` 兩個停止列。修法不是把 parser 寫得更嚴——那只會讓第四份私有窄化加入既有的三方分歧——而是讓判定只剩一份實作：tier 前綴抽取（其後理由、裝飾、` via <來源>` 後綴皆合法）、延期語彙偵測、`### Blocking` 讀取、三訊號 gate、原值 surface 全在 `scripts/lib/actionability.sh`，本 skill 只讀它的 exit code。**只換 parser 不呼叫 verdict 等於沒修**（PR #318 verify CRITICAL-1）。完整規定見 [`references/actionability-gate.md`](../../references/actionability-gate.md)。

**Simple / Plan case 執行**：

1. 從 Implementation Plan（Step 2 剛 comment 的）擷取每個 `- [ ]` bullet 當 task subject
2. 對每個 bullet 呼叫 `TaskCreate`，subject 用 bullet 第一行、description 用完整 bullet（含子項）
3. 保留 task IDs 的映射表（`bullet_index → task_id`），之後用來 `TaskUpdate`

> **為什麼用 harness-level TaskList 而不是只靠 comment checkbox?**
> Comment checkbox 是**紀錄**，TaskList 是**即時狀態**。TaskList 讓進度在 UI 可視化、session 中斷不會丟狀態、完成一項就打勾。兩者並存：TaskList 是工作中的 source of truth，`## Implementation Complete` comment 是工作後的不可變紀錄。

### Step 3: TDD 執行 + Task tracking（v2.90.0+ #209: superpowers delegation）

**Pre-flight（code 變更項必經；適用範圍與例外見下段）** — per spec `superpowers-integration`「Dual pre-flight at delegation sites」：

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/check-plugin-presence.sh" \
  claude-plugins-official superpowers test-driven-development || exit 1
```

缺 plugin 或缺目標 skill → helper 印出含一步安裝指令（`claude plugin install superpowers@claude-plugins-official`）的錯誤，**立即 abort**。不做 vendored fallback、不 silent degrade（#209 D2）— superpowers 是 install-time hard dependency（plugin.json `dependencies` 已宣告，正常安裝下必在；缺席代表安裝壞了，該修安裝而不是繞過紀律）。

**適用範圍（#209 R1 verify F8）**：pre-flight 針對會走 TDD delegation 的 code 變更項；若本次變更清單**全部**屬下方「IDD 專屬路由例外」（純 prose / `with_skill`），此 pre-flight 可跳過 — 該路由本來就不 invoke superpowers。**注意（F10 → #212 已解）**：pre-flight 現亦查 enabled 狀態 — disabled 會在 pre-flight 即 exit 3 並印 enable 指令；CLI 缺席時 graceful degrade 回磁碟檢查。

> **有 change 時（#480）**：pre-flight 照常跑（superpowers 的 TDD 紀律不變），然後照契約第 4 步：change 被 park 時先 `spectra unpark`，再照契約第 4 步跑 `spec-change.py scrub-authors`（park 會把 change 移出工作樹，#611），然後 `Skill(skill="spectra-apply", args="<change 名稱>")`（無人值守時 args 附上契約第 3 步那一段；跑法與 propose 相同，照契約第 1 步的「呼叫 Spectra 的 skill」選，#560）逐項做 `tasks.md`：每個 Example 的測試先寫、先看到它失敗，測試檔帶 `spectra-scenario: <capability> / <Scenario 標題> / <Example title>` 標記（契約第 3 步，#795）。下面的逐項流程用在沒有 change 的 issue（宣告 `no behaviour change`、`third-party clone`）。

每個變更項依序執行：

0. **TaskUpdate → `in_progress`**（開始做這一項之前）

1. **TDD 執行 = `superpowers:test-driven-development`（canonical process source）**

   invoke `Skill(skill="superpowers:test-driven-development")`，依該 skill 的 RED → GREEN → REFACTOR 紀律完成本變更項的測試先行與最小實作。IDD 不再內嵌自己的 TDD 步驟敘述 — 執行框架以 superpowers 為 single source（同 idd-verify 依賴 pai canonical 引擎的先例，#209 D3）。

   **Wrapper 補充紀律（issue-anchored，superpowers 結構上無法涵蓋 — #209 R2 verify）**：測試描述用 **issue 的語言**（superpowers 是 issue-agnostic，不知道當前 issue 語彙）；commit 前**全套件**測試綠（上游 GREEN checklist 已含 "All tests pass"，此處為 IDD 端再保險，防 collateral regression）。

   **IDD 專屬路由例外（不 delegate）**：
   - **deliverable 是 prose**（信件、新聞稿、論文段落等非 code 文本）：跳過正式測試，改用 perspective-writer 的 anti-pattern checklist 作驗收 gate
   - **Step 1.5 設了 `with_skill`**：呼叫該 skill 完成寫檔，不直接 Edit
     ```python
     # 範例：with_skill="perspective-writer"
     Skill(
       skill="perspective-writer:perspective-writer",
       args=f"{strategy_item_description}. Extra: {extra_text}. Issue: #{NUMBER}"
     )
     ```
     Sub-skill 完成後 idd-implement 接手後續步驟（commit / checklist update）

2. **Commit**（IDD wrapper 紀律，不 delegate）
   ```bash
   git add {changed files}
   git commit -m "fix: {description} (#NNN)"
   ```

3. **TaskUpdate → `completed`**（確認該項真的做完了才打勾）

**跑專案測試的指令（#467）**：專案沒有自己的測試指令時，全套件用 `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/project-test.py" plan --cwd "$CWD" --interaction <attended|unattended>` 印的 `shell`（pytest 與 `swift test` 預設平行）。exit 5 問使用者一次、exit 3 用專案自己的指令、exit 4 停下；平行下有失敗先照 [`references/project-tests.md`](../../references/project-tests.md) 序列重跑再判定。`report` 那一行寫進 Step 5 的 `**Tests**`。

**鐵律**：

- 測試還在 red → 不能 `completed`
- 只改了一半、等使用者確認 → 維持 `in_progress`
- 完全不做了（scope 調整、won't fix）→ 用 `TaskUpdate` 改 subject 加 `[SKIP]` 前綴，維持 `pending` 或改 `deleted`；之後在 `## Implementation Complete` comment 裡寫成 `- [~]` 或 `- [-]`（見 CLAUDE.md Checklist Conventions）

### Step 4: Scope 守衛

實作過程中發現的問題：

| 發現 | 處理 |
|------|------|
| 不相關的 bug | 開新 issue，繼續 #NNN |
| 不相關的 code smell | 開新 issue，繼續 #NNN |
| #NNN 的前置依賴 | 確認是否 blocker。是 → 先處理依賴；不是 → 記錄在 issue comment |
| 比預期更大的改動 | 停下來，回到 diagnosis 重新評估 |

**鐵律**：不在 #NNN 的 branch 上修不相關的東西。

### Step 4.5: Spec close-out（#480）

有 change 時，在貼 Implementation Complete 之前照 [`references/spec-wrapper.md`](../../references/spec-wrapper.md) 第 5 步收尾，順序固定：`spectra-verify` → `spectra archive <名稱> -y` → 確認封存落在這個工作樹 → `spec-change.py archive-settle`（#557）→ `spec-change.py scrub-authors`（#611）→ commit `chore: archive <名稱> (#N)` → `spec-change.py" links` → `spec-change.py" archived --ref HEAD`。任何一步沒過就停下修，不貼 Implementation Complete，不開 PR。

沒有 change（其他三種宣告）→ 跳過這一步。

### Step 5: Checklist Sync + 完成確認

所有變更清單項目完成後：

**Step 5a: Checklist Sync**

> **有 change 時（#480）**：Step 2.5 沒有建 TaskList，沒有東西可同步。checklist 改從封存後的 `openspec/changes/archive/<日期>-<change 名稱>/tasks.md` 逐項抄寫（勾選狀態照原樣），標題寫 `### Checklist (synced from tasks.md)`；有幾個 change 就依時間順序各抄一份。下面的表格與鐵律用在沒有 change 的 issue。

`## Implementation Complete > ### Checklist` 在 v2.73.0+ 是 **authoritative_source winner**(priority 1 in [`rules/append-vs-modify.md`](../../rules/append-vs-modify.md))— 一旦本 Step 寫回此 section,所有 downstream gate(`idd-close` Step 0 / `idd-verify` checklist scan / `idd-update` body sync gate)都以該 section 為 implementation truth source,Strategy / Implementation Plan 的 `- [ ]` 視為 superseded snapshot 不再 gate-block。 若本 Step 跳過(無 Implementation Complete > Checklist),downstream gate fall back legacy scan all sources(保留 backward compat,但 Strategy/Plan checkbox 會被視為「未完成」可能 refuse close)。

呼叫 `TaskList` 取當前所有 task 狀態，對照 Implementation Plan 的 bullet，把最終狀態寫回 `## Implementation Complete` comment 的 checkbox：

| TaskList status | Comment checkbox | 意義 |
|-----------------|------------------|------|
| `completed` | `- [x]` | 做完，測試通過 |
| `in_progress` | `- [ ]` | ⚠️ 還沒做完——**不該走到 Step 5** |
| `pending` | `- [ ]` | ⚠️ 還沒開始——**不該走到 Step 5** |
| subject 含 `[SKIP]` | `- [~]` | 刻意跳過（須在 comment 附說明原因）|
| `deleted` | `- [-]` | 決定不做（scope 調整 / won't fix）|

**鐵律**：若 TaskList 還有 `pending` 或 `in_progress` 的 task，**停下**——回到 Step 3 做完，或明確改成 `[SKIP]` / `deleted` 並說明原因。不能用 `- [x]` 假裝做完了。

```bash
git status --short
git diff --stat HEAD~{N}
```

**Step 5b: 完成前驗證（v2.90.0+ #209: superpowers delegation）**

Pre-flight（同 Step 3 的 dual pre-flight 契約，缺席 fail-fast）：

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/check-plugin-presence.sh" \
  claude-plugins-official superpowers verification-before-completion || exit 1
```

**適用範圍（同 Step 3，#209 R2 verify）**：純 prose / `with_skill` 變更清單的 invocation 不經 superpowers delegation — 本 pre-flight 一併跳過，完成前驗證改用 perspective-writer anti-pattern checklist 或 sub-skill 自身驗收。

通過後 invoke `Skill(skill="superpowers:verification-before-completion")` 執行完成前驗證紀律。驗證框架 delegate 給 superpowers；以下 **IDD wrapper 檢查**保留（issue-anchored，superpowers 不覆蓋）：

- 每個 commit 都引用了 #NNN？
- 變更範圍跟 diagnosis 的 strategy 一致？
- 沒有超出 scope 的改動？
- TaskList 最終狀態與 `## Implementation Complete` comment 的 checkbox 一致？

**如果有產出圖表**，交給 `scripts/attach-upload.py`，規則與附件相同：[`rules/process-attachments.md`](../../rules/process-attachments.md)〈公開 repo：先不上傳，問一次〉與下一節。互動時先加 `--check` 跑一次，印出 `ask` 才問；無人值守時不問、不上傳、不停下：

```bash
CWD='<CWD>'   # 這次實作的 clone：設定 attachments_mode 從這裡讀，只存本機的檔案放這裡（#420）
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" dir="$CWD" || exit 1
# --no-upload：使用者說這次不上傳就填 yes，否則 no。沒填好 script 會停下，不上傳
FIG_LIST=$(mktemp)   # $SCRUB_LEVEL 照 rules/privacy-scrubbing.md 解析；PUBLIC_POLICY=upload、CREATE_RELEASE=yes 只在使用者同意時設
IDD_CALLER=idd-implement python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/attach-upload.py" --repo "$GITHUB_REPO" --issue "$NUMBER" --scrub-level "$SCRUB_LEVEL" \
  --no-upload '<yes|no>' --cwd "$CWD" \
  --public-policy "${PUBLIC_POLICY:-skip}" --create-release "${CREATE_RELEASE:-own}" --release "${ATTACHMENTS_RELEASE:-attachments}" \
  --record-file "$FIG_LIST" --file "<圖檔路徑>" --desc "<ASCII 描述>"
FIG_RC=$?; cat "$FIG_LIST"; [ "$FIG_RC" -eq 0 ] || echo "✗ 圖表沒有上傳（exit $FIG_RC）" >&2
```

`uploaded` 行的 URL 是圖片連結；印出清單（沒有上傳，或只存本機）時，把它原樣放進下面 comment 的 `### Figures`，圖的說明照寫。上傳失敗（exit 1）就在同一處寫明，實作照常往下。

**Comment 實作摘要到 issue**（含圖片）：

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" comment $NUMBER --repo $GITHUB_REPO --scrub-attested "$SCRUB_LEVEL" --body "$(cat <<'EOF'
<!-- idd:comment type=implementation-complete -->
## Implementation Complete

**Spec**: {change <名稱>[, <名稱>…] | no behaviour change | third-party clone | declined by the repository owner}

{只有這張 issue 做完而 repo 內沒有任何改動時才加這一行，寫法固定（#866）：**Repository change**: none}

**Tests**: {`project-test.py plan` 的 `report`：parallel（幾個 worker）或 serial（原因）；平行下失敗、序列通過的測試照 `classify` 的 `report` 列出 | 專案自己的指令 | 沒有跑測試（原因）；只跑既有測試、沒有改測試時寫在 **Tests**: 這一行，不寫成打勾項目（#874）}

### Checklist (synced from {TaskList | tasks.md})
- [x] {plan item 1} → commit {hash}
- [x] {plan item 2} → commit {hash}
- [~] {plan item 3} — skipped: {reason why we chose not to do this now}
- [-] {plan item 4} — won't fix: {why this is out of scope}

> Legend: `- [x]` done · `- [~]` skipped (may revisit) · `- [-]` won't fix (scope)
> `idd-close` will refuse to close if any `- [ ]` remains in this checklist.

### Changes
- {commit 1 hash}: {description}
- {commit 2 hash}: {description}

### Files Changed
{git diff --stat output}

### Figures (if any)

**鐵律：每張圖下方必須附內容說明**。圖不會自己解釋自己——只貼圖沒文字，讀者需要回去翻 script 才能理解。說明必須包含三個要素：

1. **資料**：N、變項、組別、誤差線意義（圖上看不到的資訊要補）
2. **統計**：檢定方法、p-value、effect size、CI（若有）
3. **結論**：一句話說明圖在講什麼（方向、顯著性、實務意義）

格式：

```markdown
![{description}]({attach-upload.py 印出的 URL})

**圖 X. {Figure title}** — {資料描述}。{統計結果}。{結論一句話}。
```

實際範例：

```markdown
![5-group total score](https://.../fig1.png)

**圖 1. 5-group 記憶表現比較** — 每組 N=13（Speaker / NN / NY / YN / YY），誤差線 ± SE。ANCOVA (group + MS_c) 中 RobotAgent contrast β=+1.09, p=.005；加 Age + MoCA 後 p=.0005。Speaker (53.8%) 顯著低於 Exp2 四組平均 (71.0%)，差距 17 個百分點——老師「Speaker 最佳」假設被反駁。
```

若圖是探索性/視覺化、沒跑特定檢定：說明仍要寫圖呈現的模式（何者高何者低、分布特徵）與是否符合主結論。

### Scope Compliance
{是否有超出範圍的改動，如有則說明}

**與 Strategy 不同之處**：{實作時換了 Strategy 的做法才寫，一行：哪一項、改成什麼、為什麼；沒有就寫 (none)}

### Next: verification pending
EOF
)"
```

**與 Strategy 不同之處（#377）**：做法是你換的，使用者沒有定案，所以只在 Implementation Complete 寫這一行，不改寫 Diagnosis 的 `### Strategy`。使用者定案的改變照 [`rules/issue-write-back.md`](../../rules/issue-write-back.md) 寫回。根因寫錯不是換做法，照下面 Step 5.2 列成提議。

### Step 5.2: Proposed Corrections（#379）

**觸發**：實作時發現的根因與 Diagnosis 不符，或 issue 正文、某則 comment **已發表**的敘述被實作證明是錯的。沒有這類項目就不加。

在 Implementation Complete 留言末尾加 `### Proposed Corrections` 表，一項一列。表的欄位、每一格怎麼寫、目標不是你自己寫的內容時改提什麼、attended 逐項詢問後才以 `/idd-edit … --correct` 執行、**unattended 只列不做**、本 skill 永不自己 PATCH 目標：全部照 [`idd-verify` Step 3.5](../idd-verify/SKILL.md) 的規則，這裡不另寫一份。

### Step 5.5: Open PR (PR path only, idempotent)

**Skip if direct-commit path was chosen in Step 0.5, or if the args carry `--pr-by-caller`**（#416）：`/idd-all` 自己在 verify 與 `pr-check` 之後 push 並開 PR，這裡不 push、不開 PR，commit 留在目前的 branch 上。

Idempotent — if a PR already targeting `$BRANCH` is open, skip creation. verify-fix iterations re-running idd-implement won't duplicate.

```bash
# Re-confirm: only proceed if PR path, and not when the caller pushes and opens the PR (--pr-by-caller, #416)
[ "$PATH_CHOICE" != "pr" ] && exit 0
# Fill in from the arguments of this skill: yes when they hold --pr-by-caller, no when they do not. A block runs in a
# shell of its own, where $* is always empty, so the answer cannot be read here; left empty, the block stops.
PR_BY_CALLER=""
case "$PR_BY_CALLER" in
  yes) echo "→ --pr-by-caller: not pushing and not opening a PR here; the caller does, after verify"; exit 0 ;;
  no) ;;
  *) echo "STOP: Step 5.5: set PR_BY_CALLER to yes or no from the arguments of this skill, and run this block again — nothing was pushed" >&2; exit 1 ;;
esac
# The privacy level of the pull request's title and body (rules/privacy-scrubbing.md), filled in here (#832, #414)
SCRUB_LEVEL='<SCRUB>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" scrub="$SCRUB_LEVEL" || exit 1

# Idempotency check
EXISTING_PR=$(gh pr list --repo "$GITHUB_REPO" --head "$BRANCH" --state open --json number -q '.[0].number')
if [ -n "$EXISTING_PR" ]; then
    echo "→ PR #$EXISTING_PR already open for $BRANCH; skipping creation."
    exit 0
fi

git push -u origin "$BRANCH"

PR_TITLE=$(gh issue view "$NUMBER" --repo "$GITHUB_REPO" --json title -q .title)

PR_BODY=$(cat <<EOF
Refs #${NUMBER}

## Summary
{from issue title + Implementation Plan}

## Checklist
- [x] Diagnose
- [x] Implement (${COMMIT_COUNT} commits)
- [ ] Verify (run /idd-verify #${NUMBER})
- [x] **Verify-gated**: post-verify PASS = ready to merge → after merge, run /idd-close to finalize this issue (manual gate + closing summary; no auto-close trailer)

---
Generated by /idd-implement on PR path. **Do NOT add a GitHub close trailer** (Closes/Fixes/Resolves) — IDD discipline requires manual /idd-close after merge to enforce checklist gate + closing summary.
EOF
)

# （#832）PR 的標題與正文也經 gh-egress.sh 送出，隱私等級是這個區塊開頭填的 $SCRUB_LEVEL。
# 結束碼 10 以上是 wrapper 拒絕了標題或正文（原因在它印的那幾行，改掉再送）；10 以下是 gh 失敗。
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" pr-create --title "$PR_TITLE" --body "$PR_BODY" \
    --base "$DEFAULT_BRANCH" --head "$BRANCH" --repo "$GITHUB_REPO" --scrub-attested "$SCRUB_LEVEL"
```

完整 PR body template + branch naming + 禁止 trailers 的理由見 [pr-flow.md](../../references/pr-flow.md)。

### Step 5.7: Sister Bug Sweep (v2.44.0+, kiki830621/ai_martech_global_scripts#526)

**Per IC_R011 follow-up filing checkpoint** (see [`references/ic-r011-checkpoint.md`](../../references/ic-r011-checkpoint.md))。

**Trigger condition**: 在 chain to /idd-verify (Step 6) 前，review session log from Step 1 (Read Issue) through Step 5.5 (PR opened, if applicable) for sister-bug discoveries surfaced during TDD execution (Step 3) — manual reproduction often reveals same-root-cause sister bugs in adjacent files. Empty list 是合法結果，但 step 本身不可省略。

**Per-step deviation**:
- **Reproduction trace evidence**: surface candidates from session log + grep paths + TDD reproduction trace (not just diffs). 2026-05-03 cluster pattern `#510 → #518 → #520` (gen_*.R / fix_wiser / _build.R, 3 separate same-pattern bugs each required user manual reminder to file) motivates the SHALL strength here — without mechanical checkpoint, AI spirit-alignment drifts.
- **Source footer** (per canonical §7): each filed issue body MUST contain `**Source**: surfaced during /idd-implement #$NNN reproduction (Step 5.7)`.
- **Chain manifest write** (additive, v2.55+ #44 / v2.60+ #46 schema v2): when chain context is active, also append a machine-readable entry per [`references/spawn-manifest.md`](../../references/spawn-manifest.md). Sister bugs from same-cause reproduction are typically `same_skill=true`. Root id: prefer `IDD_CHAIN_CURRENT_ROOT_ID` env var, fallback to `$NNN`; if both unset/empty, skip manifest write explicitly (defensive guard per #46 L2):

  ```bash
  ROOT_ID_FOR_MANIFEST="${IDD_CHAIN_CURRENT_ROOT_ID:-${NNN:-}}"
  if [ -n "$ROOT_ID_FOR_MANIFEST" ]; then
    bash "${CLAUDE_PLUGIN_ROOT}/scripts/manifest-append.sh" \
      "$REPO_ROOT" "$NEW_ISSUE" "idd-implement" "Step 5.7 sister bug sweep" \
      "sister-bug" "$item_same_file" "true" "$item_title" "$ROOT_ID_FOR_MANIFEST" \
      || echo "⚠ spawn manifest: #$NEW_ISSUE was not recorded (manifest-append.sh exit $?, its message is above)" >&2   # no manifest is exit 0 (#812)
  fi
  ```

**沒有寫入權（#859）**：開任何 issue 之前先跑（`<AUDIT_FILE>`：先用 Write 工具把稽核區塊寫進 repo 以外的暫存檔，內容不寫進指令；沒有候選就用 `/dev/null`）；不是 `sweep: write`（沒有那一行也算）時照 [`references/third-party-target.md`](../../references/third-party-target.md)〈sister sweep〉：不開、Implementation Complete 不加這個區塊，候選列在本 skill 的輸出。

```bash
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" sweep --repo '<owner/repo>' --number '<N>' --name sister-bugs.md --cwd '<CWD>' < '<AUDIT_FILE>'
```

**Audit trail target**: `### Sister Bugs Filed (mid-impl)` in Implementation Complete comment (since v2.44.0; the heading itself carries no version or issue number, canonical §4.1) (PATCH the Step 5-posted comment to append this section per canonical §4.1 heading conventions). **`(category: audit-block-append, scope: "### Sister Bugs Filed")` per [`rules/append-vs-modify.md`](../../rules/append-vs-modify.md)** — adds new audit block to named section without modifying existing Implementation Complete prose.

**Default behavior (v2.72.0+)**: File by default per canonical §1.1. Skip requires 3-category taxonomy per canonical §1.4.

提示下一步：`/issue-driven-dev:idd-verify #NNN`

## Commit 規範

> **User-facing canonical**：[`rules/commit-issue-reference.md`](../../rules/commit-issue-reference.md)（#214）— 四條鐵律以該檔為準。

```
<type>: <description> (#NNN)
```

- type: `fix` / `feat` / `refactor` / `docs` / `test` / `chore`
- description: 用 issue 的語言描述改了什麼
- **必須**引用 issue：用 `(#NNN)` 或 `Refs #NNN`（會產生 cross-link 但**不會** auto-close）

### 禁止用 `Closes` / `Fixes` / `Resolves` trailer

**Do NOT** use GitHub 的 auto-close trailers in IDD commits:

```
❌ fix: resolve foo (#42)\n\nCloses #42
❌ fix: resolve foo\n\nFixes #42
❌ fix: resolve foo\n\nResolves #42
✅ fix: resolve foo (#42)
✅ fix: resolve foo — Refs #42
```

**為什麼禁止**：

1. **Auto-close 繞過 `idd-close` 的 Step 0 Checklist Gate Check**。GitHub 直接把 issue closed，`idd-close` 從未執行，沒人驗收 `Strategy` / `Implementation Plan` 的 checkbox 狀態——這違反 v2.17.0 的核心契約「沒打勾就不關」。
2. **沒有 Closing Summary**。auto-close 只改 issue state，不 post 任何 comment。3 個月後回來看 issue 只會看到 diagnosis + implementation plan，然後突然 closed——沒有 Solution / Verification / Root Cause 的最終紀錄。
3. **Issue 流程的 audit trail 斷裂**。IDD 的承諾是「每個 issue 都有 verified resolution」。auto-close 跳過這層驗證，變成「實作完就算結案」，退化成純 GitHub workflow。

### 正確的 close 流程

close 一律透過 `/idd-close #NNN` skill 走：

1. `idd-close` Step 0 掃 checklist gate
2. 若有未勾 todo → refuse（v2.17.0 行為）
3. 若全部勾完 → post Closing Summary
4. 最後由 skill 呼叫 `gh issue close` 關閉

這樣 gate 和 summary 都有保障，而且 issue 仍然會被實際關掉。

### 如果不小心用了 trailer 怎麼辦

1. Push 之後 GitHub 立刻 auto-close — 來不及挽救
2. 補救做法：
   - 仍然走 `/idd-close` 的精神，用 retroactive mode：post 一個標明 `(retroactive — auto-closed via Closes trailer)` 的 Closing Summary，確保 audit trail 完整
   - 不要 reopen → re-close，這是 noise
3. Amend commit 拿掉 trailer 只在 **commit 尚未 push** 時可行；push 之後 trailer 的 side effect（auto-close）無法 undo

**歷史脈絡**：`Closes` trailer 看起來很方便，#1/#2/#6 的 zombie issue 就是因為**沒用** trailer 而堆積 26 天。但 v2.17.0 introduced gate check 後，trailer 的「方便」變成了 gate bypass。正確的合成：**用 skill 關 issue**，skill 會負責既 enforce gate 又實際 close 掉（透過 `gh issue close`），兩全其美。

## Auto-Update

Implementation comment 完成後，自動執行 `idd-update` 更新 issue body 的 Current Status（phase → `implemented`）。

**Dashboard update（#133）**：phase → `implemented` 的同一時點，依 [`references/dashboard-comment.md`](../../references/dashboard-comment.md) 更新 dashboard comment（`<!-- idd:dashboard -->` marker 定位；無則首發經 gh-egress；對 repo 沒有寫入權時不貼，見契約檔〈更新機制〉第 0 步，#364）。內容：現況 = 改了什麼一句話 + PR ref；你該做什麼 = review PR。只綁 phase 轉換，commit / finding 等中間進度不觸發。

## Next Step

輸出的最後一行寫明實際工作的目錄與 branch（#488）：Step 0.4 可能已經把工作換到獨立的 clone，呼叫這個 skill 的流程要靠這一行知道。做完或中途停下都印：

```bash
echo "→ worked in: $CWD (branch $(git -C "$CWD" branch --show-current))"
```

實作完成後，進入 `verify`（在 clone 裡做的，帶 `--cwd <上面那個目錄>`）：

```
/issue-driven-dev:idd-verify #NNN
```
