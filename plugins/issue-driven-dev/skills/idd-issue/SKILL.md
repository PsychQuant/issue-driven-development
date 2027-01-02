---
name: idd-issue
description: |
  建立 well-documented GitHub Issue。每個改動的起點。
  Use when: 報 bug、追蹤需求、任何需要正式記錄的工作。
  防止的失敗：改了東西卻沒有文件記錄「為什麼改」。
argument-hint: "[description or path to .docx] [--target owner/repo] [--from-discussion url|number] [--no-upload] [--cwd /path/to/clone]"
allowed-tools:
  - Bash(gh:*)
  - Bash(cp:*)
  - Bash(ls:*)
  - Read
  - Write
  - Edit
  - Glob
  - Grep
  - AskUserQuestion
---

# /issue — 定義問題

> **Cloud session（#416）**：在 Claude Code 雲端 session（`CLAUDE_CODE_REMOTE=true`）裡，GitHub GraphQL 被封鎖：本 skill 的 `gh issue|pr|label|repo` porcelain 與 `gh auth status` 依 [`references/claude-code-remote-tools.md`](../../references/claude-code-remote-tools.md) 改走 REST（讀取用 `scripts/lib/gh-rest.sh`，issue 寫入仍經 `scripts/gh-egress.sh`）。

每個改動都從 issue 開始。Issue 是人和 AI 的介面。

## Configuration

Target repo resolution follows the [config-protocol](../../references/config-protocol.md). Six mechanisms in priority order:

```
1. --target <owner/repo|group:label> flag    ← runtime override (this invocation only)
2. ask_each_time + candidates/groups menu    ← prompt picker from config
3. Predicate-based auto-selection (when)     ← path/title/label predicates pick default
4. Cascading config (walk up)                ← closest .claude/issue-driven-dev.local.json wins
5. git remote fallback (fork-aware detect)   ← first-run setup, writes config
6. Groups (orthogonal): multi-repo issues    ← primary + tracking issues with cross-links
```

Schema (full, see [config-protocol](../../references/config-protocol.md) for details):

```json
{
  "github_repo": "owner/repo",
  "github_owner": "owner",
  "attachments_release": "attachments",
  "tracking_upstream": "upstream/repo",
  "candidates": [
    {
      "label": "Music workspace",
      "github_repo": "kiki/music-notes",
      "when": { "path_contains": "creative/music" }
    },
    {
      "label": "Plugin marketplace (auto by title)",
      "github_repo": "PsychQuant/psychquant-claude-plugins",
      "when": { "title_matches": "(?i)\\b(plugin|mcp|skill)\\b" }
    }
  ],
  "groups": [
    {
      "label": "Cross-package bug",
      "repos": [
        {"github_repo": "PsychQuant/foo", "role": "primary"},
        {"github_repo": "PsychQuant/bar", "role": "tracking"}
      ],
      "when": { "label_in": ["cross-package"] },
      "tracking_body_mode": "minimal"
    }
  ],
  "ask_each_time": false
}
```

`candidates` / `groups` / `when` / `ask_each_time` are all optional. Without them, behavior is identical to v2.22.x (single-target).

### Why monorepo + predicates + groups

- **Sub-packages** in a monorepo often have separate upstream repos → cascading config + path predicates auto-route by `cwd`.
- **Same `cwd`, different topic** (e.g. infrastructure issue vs. package bug) → content predicates (`title_matches`, `label_in`) re-resolve after Step 2.
- **Cross-package issues** (one logical change touching multiple repos) → groups create a primary + tracking issues with bidirectional cross-links.

See [config-protocol](../../references/config-protocol.md) for full algorithm, predicate reference, and edge cases.

### Fork-aware Target Selection（為什麼）

Fork 有兩種相反的使用情境：

| 情境 | 正確 target |
|------|------------|
| **Contributor fork** — 要回饋上游、報 bug、提問 | upstream |
| **Customization fork** — fork 下來自己用、記個人 TODO | own fork |
| **Divergent fork** — 路線分岔後變成自己的專案 | own fork |

硬性預設任何一邊都會錯一半情境。所以第一次執行必須**強制讓使用者選**，然後記住。

## Execution

### `last`：把剛才談的同一個主題整理成一張討論 issue（#775）

引數裡有單獨的 `last` 這個字時，先讓 script 讀引數（`<ARGS>` 是收到的引數，一個引數一個字）：

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/issue-last.py" args -- <ARGS>
```

`mode` 是 `other`：照下面的一般流程，行為不變。`refuse`：把 `reason` 告訴使用者，停下。`last`：改照 [`references/issue-last.md`](../../references/issue-last.md)（取材、段落、查重、檢查都在那裡與 `scripts/issue-last.py`）；它沿用 Step 0.5、0.6、2.6 與 3.A，不進 multi-finding、Step 3.B、4.5、4.7。

### Step 0: Bootstrap Stage Task List（強制)

**在動任何事之前**先用 `TaskCreate` 為這個 stage 建 todo list,確保每個 sub-step 都被追蹤:

```
TaskCreate(name="detect_target_repo", description="Step 0.5: 解析 target — --target flag → walked-up config → predicate pre-resolve → fork/third-party detection (順序: fork E2 → third-party E-TP → E1)")
TaskCreate(name="read_source", description="讀取來源(docx → mcp__che-word-mcp 讀文字 + 列圖片)")
TaskCreate(name="seed_from_discussion", description="Step 1.7 (v2.95+, #221): 僅當 --from-discussion <url|number> — GraphQL 讀 discussion（含 node id）→ 以 ## Provenance（URL + author + opening post verbatim blockquote）seed 草稿 body → 走正常 pipeline；建案後 back-reference 回文 draft-and-confirm（unattended = draft-only 絕不 post，印於 Step 5 report）")
TaskCreate(name="gather_info", description="Step 2: 蒐集 title / type / priority / description")
TaskCreate(name="reresolve_target", description="Step 2.5: 用 title/labels 重評 content predicates,若新匹配 != tentative_default 則問使用者要不要切")
TaskCreate(name="resolve_mentions", description="若有 --mention 或 description 含 @xxx，強制走 rules/tagging-collaborators.md 協定（v2.32.0+）")
TaskCreate(name="privacy_scrub_gate", description="Step 0.6: 依 repo visibility 解析 $SCRUB_LEVEL (third-party=enforce / own-public=warn / private=light)；每次 egress 前對 drafted body 跑 rules/privacy-scrubbing.md 的 LLM 語意自審，並一律經 scripts/gh-egress.sh --scrub-attested 派送（不直接 gh issue，#202）")
TaskCreate(name="create_issue", description="Step 3: gh issue create — Single mode / Group mode / Bundle mode(--parent / --blocked-by / --bundle-mode,見 Step 3.B),body 含已驗證的 @login；經 scripts/gh-egress.sh 派送（#202），有 mention 時帶 --mention-attested <resolved-logins>（#117 mention net；未帶會被 refuse）")
TaskCreate(name="resolve_parent_link", description="Step 3.B: 若 --parent <N> set,驗證 #N 在 target repo + idempotent PATCH parent body task list(見 references/bundle-flags.md § Edit Algorithm)")
TaskCreate(name="apply_blocked_by", description="Step 3.B: 若 --blocked-by <M>[,...] set,三層 fallback chain — body blockquote(unconditional)+ GraphQL addBlockedBy(嘗試,錯誤原樣印出)+ parent annotation(若 --parent co-used)")
TaskCreate(name="orchestrate_bundle_mode", description="Step 3.B: 若 --bundle-mode <ordered|unordered> set,建 epic + N children + 自動套用 --parent + (ordered 時)Blocked-by 鏈;與 group 模式互斥")
TaskCreate(name="attach_images", description="Step 4: 有附件才跑 scripts/attach-upload.py（先 --check；公開 repo 先不上傳，互動時問一次、無人值守不問）— 上傳了就把連結寫進 issue body；沒上傳由 script 把清單寫進 body。沒有附件就直接標 completed")
TaskCreate(name="create_milestone", description="來源為文件時自動建立 milestone 並指派(見 Step 4.5)")
TaskCreate(name="clarity_surface", description="Step 4.6: delegate to /idd-clarify $NEW_ISSUE_NUMBER per IC clarity axis (skip in --multi-finding mode); with a person present it asks the unanswered rows at once (its Step 6.5, #422); failure → emit 'deferred' placeholder block + continue to Step 4.7 (per #135 v4 composable primitive design)")
TaskCreate(name="linked_context_sister_sweep", description="Step 4.7: scan body draft + linked attachments + recent session conversation for sibling-concern markers (also / additionally / 另外 / 順便 / etc); if hits AskUserQuestion 3-option per canonical references/ic-r011-checkpoint.md; PATCH just-created issue body with `### Linked-Context Siblings Filed` audit trail (advisory, non-blocking, per IC_R011 #529)")
TaskCreate(name="tag_baseline", description="Step 3.6 (#85): if config auto_tag.enabled (default on), tag idd-{N}-baseline at the commit the remote default branch points to (fetched; never the local HEAD, #628) (rollback anchor) + git push push_remote. The tag is made in the repository of the issue (#645): by git only when this directory is a clone whose origin is that repository, otherwise through the API with no local tag and no push. Idempotent (tag exists → skip + note); graceful-skip on push failure (never abort). Skip when auto_tag.enabled=false.")
TaskCreate(name="report_and_stop", description="回報 issue number/URL(group 模式列全部 + cross-link),停下等使用者決定下一步")
```

完成每一步立即 `TaskUpdate → completed`。**靜默完成 = 違規**。中途若發現要分更多 sub-tasks(例如批次建 10+ issues),用 `TaskCreate` 補加。

**為什麼**:確保文件來源等多要點情境,「建 issue」→「建 milestone」→「上傳圖片」→「指派 issues」等步驟不會漏掉。歷史上看到「建完 issue 忘了建 milestone」的錯誤(見 idd-issue 2.18.0 之前的 5 個 source-file labels 全部沒 milestone 的 incident)。

---

### Step 0.5: 解析 Target Repo（按 config-protocol 六機制）

**Step 1 ~ 5 使用的 `$GITHUB_REPO`(或 `$GROUP`)必須在這一步決定。不可靜默 fallback。**

完整演算法見 [config-protocol.md](../../references/config-protocol.md)。下面是給 idd-issue 用的具體流程:

#### Step 0.5.A — `--target` flag（runtime override）

如果 invocation 有 `--target owner/repo` 或 `--target group:<label>`:
- `owner/repo` 形式 → 直接用該 repo,跳到 Step 1
- `group:<label>` 形式 → 從 walked-up config 找對應 group,跳到 Step 1(後續 Step 3 走 group flow)
- `attachments_release` 用 `attachments`(default)或從 walked-up config 繼承
- **不**寫入任何 config 檔案
- **不**進入 fork detection / candidates 選單
- 使用者在指令裡用文字點名 target（「開到 `owner/repo`」）視同 `--target owner/repo`（#363）

**`--cwd /path/to/clone`（#420）** 只決定一件事：Step 4 的 `CWD`，也就是附件照哪個 clone 的 `attachments_mode` 處理、只存本機的附件放在哪個工作樹。它不換 target（那是 `--target`），其他步驟也不因此換資料夾。沒有帶就是 session 所在的資料夾。路徑不是資料夾就停下，不改用 session 的資料夾。`/idd-all` 呼叫時一定會帶。

#### Step 0.5.B — Cascading config(walk up from cwd)

由 `scripts/find-idd-config.sh` 找（規則見 config-protocol mechanism 4，#830）：在 git repo 裡只找這個 repo 自己的設定，**新路徑 `.claude/.idd/local.json` 優先**，legacy 次之（#195）；外層別的 repo 或上層資料夾的設定不會生效。

```bash
CONFIG_PATH=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/find-idd-config.sh" path)
case $? in 0|1) ;;   # 1：沒有設定，CONFIG_PATH 是空的
  *) echo "✗ 讀不出 IDD 設定（原因見上）：不建立 issue，否則可能開到錯的 repo" >&2; exit 1 ;; esac
```

stderr 的 `ℹ` 行照印（哪一份設定沒有採用；只有 legacy `.md` 時，target 用同一支 script 的 `repo` 取）。

如果找到 config → 進 Step 0.5.C(predicate pre-resolve)。
如果沒找到任何 config → 跳到 Step 0.5.E(fork detection)。

#### Step 0.5.C — Predicate pre-resolve(Phase 2A,只看 path / git 類)

讀完 config 後,先掃 `groups[].when` 再掃 `candidates[].when`,評估**只用 Step 0.5 階段可看的 predicate**(`path_contains` / `path_matches` / `git_remote_matches` / `git_branch_matches` / 以及這些的 `all` / `any` / `not`組合)。內容類 predicate(`title_matches` / `label_in` 等)在 Step 2.5 才會評估,**現階段跳過**。

```
context_step05 = {
  cwd:               $PWD,
  git_remote_origin: $(git remote get-url origin 2>/dev/null),
  git_branch:        $(git rev-parse --abbrev-ref HEAD 2>/dev/null)
}

# Group 優先(更強的意圖)
matched_group = first(g in config.groups where evaluate(g.when, context_step05, only_phase05=true))
matched_cand  = first(c in config.candidates where evaluate(c.when, context_step05, only_phase05=true))

tentative_default =
  matched_group   if matched_group    else
  matched_cand    if matched_cand     else
  config.github_repo
```

`tentative_default` 可能是 `Single(repo)` 或 `Group(repos)`。記住這個值給 Step 2.5 對照。

#### Step 0.5.D — Candidates menu(`ask_each_time: true` 時)

當 walked-up config 有 `candidates` 或 `groups` 且 `ask_each_time: true`:

```
AskUserQuestion 列出每個 candidate 和 group 的 label,讓使用者選
- preselect = Step 0.5.C 算出的 tentative_default
- 顯示「(auto-matched by predicate)」標籤在被 predicate 命中的選項旁邊
```

選後 lock 這次 invocation 的選擇:**Step 2.5 不再 re-resolve**(尊重使用者明確選擇)。

如果 `ask_each_time: false` (或沒設):用 Step 0.5.C 的 `tentative_default` 進 Step 1,Step 2.5 會再 re-resolve 一次。

如果使用者下了 `--target <label>` 對應某 candidate / group,直接 match,當作 explicit choice 處理。

#### Step 0.5.E — Fork-aware detection(沒任何 config 時)

```bash
# #363: outside a git work tree there is no origin to detect from.
if [ "$(git rev-parse --is-inside-work-tree 2>/dev/null)" != true ]; then
  echo "ℹ 目前的目錄不在 git work tree 裡，沒有 origin 可以判斷：請指定 target（照 Step 0.5.A，視同 --target）。此次 target 不會被記住。"
  exit 0
fi
# 1. 拿到 origin 的 owner/repo
ORIGIN=$(git remote get-url origin 2>/dev/null | sed -E 's#(\.git)?$##; s#.*[:/]([^/]+/[^/]+)$#\1#')

# 2. 一次拿 origin 的 fork 狀態、upstream、你對它的權限、以及 repo visibility。
#    viewerPermission 折進這支 gh repo view → 省掉獨立的 push-permission probe(#192)。
#    isPrivate 同樣折進同一支 → 供 privacy-scrubbing gate 分級 (#202,零額外 round-trip)。
REPO_JSON=$(gh repo view "$ORIGIN" --json isFork,parent,viewerPermission,isPrivate 2>/dev/null)
IS_FORK=$(printf '%s\n' "$REPO_JSON" | jq -r '.isFork')
UPSTREAM=$(printf '%s\n' "$REPO_JSON" | jq -r '.parent.nameWithOwner // empty')
IS_PRIVATE=$(printf '%s\n' "$REPO_JSON" | jq -r '.isPrivate // false')   # privacy-scrubbing gate 分級用 (#202)

# 3. third-party clone 偵測(hybrid,#192)。owner-mismatch 當 cheap pre-filter;
#    不符才看權限。viewerPermission ∈ {WRITE,MAINTAIN,ADMIN} = 你能寫 → 視同自己的。
ORIGIN_OWNER="${ORIGIN%%/*}"
SELF_LOGIN=$(gh api user --jq .login 2>/dev/null)
IS_THIRD_PARTY=false
if [ -n "$SELF_LOGIN" ] && [ "$ORIGIN_OWNER" != "$SELF_LOGIN" ]; then
  VPERM=$(printf '%s\n' "$REPO_JSON" | jq -r '.viewerPermission // empty')
  case "$VPERM" in
    WRITE|MAINTAIN|ADMIN) IS_THIRD_PARTY=false ;;   # org / collaborator 可寫 → 視同自己的
    READ|TRIAGE)          IS_THIRD_PARTY=true  ;;   # 明確唯讀 → third-party
    *)                    IS_THIRD_PARTY=true        # 空 / NONE / probe 失敗 → fail-safe，且明示提示
                          echo "ℹ third-party detection: push-permission probe unavailable for $ORIGIN (viewerPermission='$VPERM') — applying conservative third-party default." >&2 ;;
  esac
fi
```

**解析順序（決策,first match wins）:E2 fork → E-TP third-party → E1。** fork 也是別人 upstream,但有自己的語意,必須**先判**,否則 third-party 會把 fork 誤吞 → double-prompt。

**E2. `IS_FORK=true` 且 `UPSTREAM` 存在**（最先判） → **強制使用 `AskUserQuestion` 呈現三選項**：

| 選項 | target | 適合情境 |
|------|--------|---------|
| **Upstream** (`$UPSTREAM`) | upstream | Bug report、feature 提議、跟原作者討論架構、PR 先行討論 |
| **Own fork** (`$ORIGIN`) | origin | 個人 TODO、客製化筆記、只給自己看的追蹤、路線分岔後的獨立專案 |
| **Both (cross-linked)** | upstream 主 + origin 追蹤 | 想貢獻上游但同時要在自己 fork 記錄進度 |

「Both」模式：等同於建立一個 ad-hoc group(primary=upstream, tracking=origin)。Step 3 會走 group flow。

**E-TP. `IS_FORK=false` 且 `IS_THIRD_PARTY=true`**（clone 別人的 repo、你無 push 權,#192） → **強制使用 `AskUserQuestion` 呈現三選項**：

| 選項 | target | 寫入 |
|------|--------|------|
| **Upstream**（原作者 `$ORIGIN`） | origin | config `github_repo=$ORIGIN`；⚠ **警示:issue 在原作者公開 repo 上人人可見** |
| **自己的 tracking repo** | 使用者給的 `--target you/repo`（**不自動建**;缺則問） | config `github_repo=<該 repo>` |
| **Local-only** | — | 不開 GitHub issue;提示 GitHub-backed idd-* 暫不可用 |

選 Upstream 或 tracking repo → 一律走 **F 的 third-party 寫法**（config 加 `pr_policy: never` + `.claude/.idd/` 寫進 `.git/info/exclude`,不污染對方 repo）。

**E1. `IS_FORK=false` 且 `IS_THIRD_PARTY=false`**（你自己的 repo / 你能寫的 org repo） → 直接用 origin,**寫 config（同既有）**,不需要詢問。與既有行為相同。

#### F. 寫回 config(僅在 Step 0.5.E 觸發時)

**先問能不能寫（#363）**：下面印 `remember: write` 才執行本節；印 `skip` 時不寫 config、不動 `.git/info/exclude`，並轉告 `ℹ` 那一行。E-TP 選「自己的 tracking repo」時設 `ETP_TRACKING=1`（#192）。規則見 [`references/third-party-target.md`](../../references/third-party-target.md)。

```bash
REMEMBER=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" remember --repo "$GITHUB_REPO" ${ETP_TRACKING:+--tracking}) || REMEMBER=skip
echo "remember: ${REMEMBER:-skip}"
```

無論 E1/E2/E-TP 選了什麼，都把結果寫入**新路徑** `$PWD/.claude/.idd/local.json`（#195：對齊 config-protocol 「new installs MUST write `.claude/.idd/local.json`」；不再寫 legacy `issue-driven-dev.local.json`。既有 legacy config 仍由 walk-up 的 legacy fallback 解析，向後相容）。`mkdir -p .claude/.idd` 後寫：

```json
{
  "github_repo": "chosen/repo",
  "github_owner": "chosen",
  "attachments_release": "attachments",
  "tracking_upstream": "upstream/repo"
}
```

`tracking_upstream` 只在 Both 模式或 fork 情境下寫入（讓後續 skill 知道 upstream 是誰）。

**E-TP（third-party clone）額外寫入（#192）**:除上面 config 外,

1. config 加 `"pr_policy": "never"`（你對 origin 無 push 權 → local direct-commit;見 `idd-all` Phase 0.5）。third-party 的 config 放新路徑 `.claude/.idd/local.json`。
2. 用共用 helper 把 IDD config 寫進 `.git/info/exclude`（per-clone、不 commit/push、**不動對方 tracked `.gitignore`**）:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/git-ignore-block.sh" \
  --target "$(git rev-parse --git-path info/exclude)" \
  --marker "IDD third-party clone config (#192)" \
  --direction exclude \
  ".claude/.idd/" ".claude/issue-driven-dev.local.json" ".claude/issue-driven-dev.local.md"
```

   helper 是 idempotent（重跑不重複、stale block 原地替換）。寫完 `git check-ignore .claude/.idd/local.json` 應回報 ignored、`git status` 不該出現任何 IDD 檔。target 用 `git rev-parse --git-path info/exclude` 而不是 `--git-dir` 拼出來的路徑:linked worktree 裡 `--git-dir` 是 `.git/worktrees/<name>`,git 不讀那底下的 `info/exclude`,只讀所有 worktree 共用的那一份（#446）。為什麼用 `.git/info/exclude` 不改 `.gitignore`:後者是 tracked 檔,改它＝在對方 history 疊 commit＝污染;前者住 `.git/` 內、永不 push、別人 clone 拿不到。

下次執行時 walked-up config 已存在,走 Step 0.5.B → C 路徑,不再詢問。

**注意**:Step 0.5.A(--target flag)和 Step 0.5.D(candidates menu)的選擇**不寫回 config** — 它們是 per-invocation 決定。

#### G. 使用者想改變 target

- 一次性切換:用 `--target owner/repo` 或 `--target group:<label>`
- 永久改:直接編輯 `.claude/issue-driven-dev.local.json`
- 全部重來:刪掉 config,讓 skill 重新跑 Step 0.5.E fork detection

#### H. 用 repo 的現行名稱搜尋（#683）

repo 改名或轉移之後，舊名稱的 `gh issue view`、`gh issue create`、`gh issue list` 都照常運作，只有搜尋會安靜地回零筆。本 skill 會搜尋既有 issue 的地方是 multi-finding 的 Step 2a：那個區塊在搜尋之前先跑 `scripts/repo-current.py` 取現行名稱。它在 stderr 印出 `ℹ`（名稱已經改了）或 `⚠`（讀不到現行名稱）時，把那一行轉告使用者；config 不改寫。規則與其他 skill 的呼叫點列在 [config-protocol.md](../../references/config-protocol.md#after-resolution-the-repositorys-current-name-683)。

---

### Step 0.6: Privacy-Scrubbing Gate（egress 前強制,v2.87.0+,#202）

**每個 GitHub egress（`create` / `comment` / `edit`）在 dispatch 前 SHALL 過
privacy-scrubbing gate。** 完整契約見 [`rules/privacy-scrubbing.md`](../../rules/privacy-scrubbing.md);
本步是 idd-issue 的落地（Phase 1,最高風險 authoring path）。

**A. 解析 strictness level（每次 invocation 一次）** — 判準與 Step 0.5.E 的 repo
classification 相同（`viewerPermission` 與 `isPrivate`）。區塊自己呼叫一次
`gh repo view`：Step 0.5.E 設的變數不會留到這個 shell。之後每個寫到 GitHub 的區塊都要填這裡印出來的 `SCRUB_LEVEL`:

```bash
# 在此重算一次:變數不跨 fenced block 存活,config-exists 路徑也沒跑 Step 0.5.E
GITHUB_REPO='<OWNER/REPO>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" repo="$GITHUB_REPO" || exit 1
GATE_REPO="$GITHUB_REPO"                 # Step 0.5 / 2.5 已解析的 target
RJ=$(gh repo view "$GATE_REPO" --json viewerPermission,isPrivate 2>/dev/null)
VP=$(printf '%s\n' "$RJ" | jq -r '.viewerPermission // empty')
PRIV=$(printf '%s\n' "$RJ" | jq -r '.isPrivate // false')
case "$VP" in
  WRITE|MAINTAIN|ADMIN)
    [ "$PRIV" = "true" ] && SCRUB_LEVEL="light" || SCRUB_LEVEL="warn" ;;
  *) SCRUB_LEVEL="enforce" ;;            # READ/TRIAGE/NONE/probe-fail → third-party fail-safe (#192)
esac
echo "SCRUB_LEVEL=$SCRUB_LEVEL"
```

| `$SCRUB_LEVEL` | 情境 | 行為 |
|---|---|---|
| `enforce` | third-party（無 write 權）| **block-with-diff** — 顯示 redaction diff、拒絕 dispatch 到 user confirm。**絕不** silent redact |
| `warn` | own-public（有 write 權 + `isPrivate=false`）| flag 一行、預設 proceed |
| `light` | private（`isPrivate=true`）| 不 block 一般 identifier;仍守 CLAUDE.md「raw 第三方逐字內容不進 remote」|

**B. LLM 語意自審（偵測,非固定 pattern — D1）** — dispatch 前對 drafted body
做語意檢查,找 private identifiers（本機 home path、`~/.claude.json` project
basename、非公開 collaborator 真名、未發表 context)。**人名由 context 語意判斷,
不用固定名單/regex/NLP name-detector**（見 rules/privacy-scrubbing.md +
`.claude/rules/attribute-assessment.md`）。`enforce` 命中 → 顯示 diff + confirm 才
繼續;`warn` 命中 → 印一行 + proceed。

**C. 一律經 choke-point wrapper 派送（enforcement — D2）** — 本 skill **所有**
`gh issue create/comment/edit` 都改成:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" <create|comment|edit> <原本的 gh args…> \
  --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}
```

wrapper deterministically enforce「自審跑過」(缺 `--scrub-attested` → refuse,
exit 3)+ 攔 2 個 zero-tolerance 機械項(literal `/Users/<name>` 與 verbatim
`~/.claude.json` 內容,exit 4)。wrapper 經 GitHub REST 送出(#416,本機與雲端相同)：
成功時 stdout 只有一行 issue 或 comment 的 URL(捕捉 `URL=$(...)` 的既有 site 不受影響)；失敗時 stdout 是空的，
exit code 是 `gh` 的(< 10)；不支援的旗標、不存在的 label 與 milestone 以 exit 14 拒絕。**`sanitize_source_label`（#75）不變** —
privacy scrubbing 是疊在上面的新語意層。

---

### Step 1: 讀取來源並保留所有原始資料

> **資料保留鐵律（HARD RULE）**
>
> 來源中**所有可擷取的素材都要保留**：擷取下來，交給 Step 4 上傳到 attachments release，或列成清單。**不問要不要保留，預設全保留**，除非擷取技術上失敗（MCP tool 不存在、檔案損毀、權限不足）才回退到「請使用者明確存到 path X」的 fallback。
>
> 不上傳的情況是封閉列舉，不得依性質相似類推：(1) 對 target repo 沒有寫入權（`$SCRUB_LEVEL` 是 `enforce`，或沒有傳值，#430）；(2) target 是公開 repo（或讀不到是否公開），而使用者沒有明說要上傳（#415）；(3) repo 的 owner 不是執行者的帳號、上面又沒有 attachments release，而使用者沒有同意建立（#430）；(4) 設定 `attachments_mode` 是 `local`，或使用者帶了 `--no-upload`（#420）；(5) 執行的資料夾不是 target repo 的 clone、設定也沒有提到它，所以不知道它的 `attachments_mode`，而使用者沒有明說要上傳（#420）。這時 Step 4 不碰那個 repo 的 release，改在 issue body 列出每個檔案的名稱、大小與 SHA-256；第 (4) 種把檔案留在 `.claude/.idd/attachments/issue-N/`（git 忽略），列出的是路徑與 SHA-256。素材仍然要全部擷取、全部列出，不能因此少列。
>
> 理由：issue 是審計軌跡。三個月後回來看 issue 應該能還原當時所有 context — 文字、圖、附件、原始連結都在。「先問使用者要不要附」會把保留責任推給人，AI 偷懶第一個跳過的就是這步。歷史上 SNQ issue（kiki830621/collaboration_gukai#5）的 PDF + 兩張時程圖就是因為這個 gap 被漏掉，後來才補。

#### Source Type Adapter

<!-- KEEP IN SYNC: plugins/issue-driven-dev/README.md#optional-per-source-type — 加新 source type 必須同步更新 README matrix -->

依來源類型挑對應的讀取 + 抽附件 tool；**Step 4 不分類型，全部交給 `scripts/attach-upload.py`**（上傳與否由 Step 4 決定）。

| Source type | 讀文字 | 抽附件 |
|-------------|--------|--------|
| `.docx` / `.doc` | `mcp__che-word-mcp__get_document_text(source_path)` | `mcp__che-word-mcp__list_images` → `mcp__che-word-mcp__export_image(image_id, output_path)` 逐張存檔 |
| `.pdf` | `pdftotext` 或 `mcp__che-word-mcp` 開啟（若可） | `pdfimages -all input.pdf prefix` 抽全部嵌入圖 |
| Telegram chat range | `mcp__plugin_che-telegram-mcp_telegram-all__get_chat_history(chat_id, limit)` 或 `dump_chat_to_markdown` | 列舉 chat 中所有帶檔案的訊息 → 每則用 `mcp__plugin_che-telegram-mcp_telegram-all__download_message_media(chat_id, message_id, output_dir)` 下載 → 只有呼叫失敗才**明列檔名 + 失敗原因**請使用者用 Telegram client 手動存檔（見下方 Telegram 流程） |
| Apple Mail / 郵件 | `mcp__plugin_che-apple-mail-mcp_mail__get_email(message_id)` | `list_attachments` → `save_attachment(filename, output_path)` |
| Apple Notes | `mcp__plugin_che-apple-notes-mcp_notes__get_note` | 同上 export 全部 inline 圖 |
| Pasted image (`[Image: source: ~/.claude/image-cache/...]`) | n/a — image-only | **立即** `cp` 到 `/tmp/idd-issue-attachments/issue_pending_XXXXXX.png` (via `mktemp`) 在 *讀到 annotation 的同一 tool turn* — see "Pasted-image immediate-persistence" below (v2.70.0+, #112) |
| 直接貼文字（無附件） | argument 直接帶文字 | n/a |
| 混合（文字 + 圖片貼上） | argument 帶文字 + `[Image:...]` annotation | **每張 pasted image 都套用 Pasted-image immediate-persistence**;使用者額外提供的 file path 直接納入 Step 4 上傳清單 |

#### Pasted-image immediate-persistence (v2.70.0+, #112)

**Why this step**: Claude Code's `~/.claude/image-cache/<session-id>/` is per-session + cleared by context compaction / session lifecycle / session-id rollover (continued session under fresh id). Step 1 → Step 4 separation (read annotation in Step 1, upload in Step 4) spans `AskUserQuestion` + Step 2.5/2.6 + Step 3 `gh issue create` + Step 4 upload — easily long enough for the cache to be evicted between turns. When this hits, Step 4's `gh release upload <image-cache-path>` fails because `ls` returns nothing; the user has to re-paste, violating the *spirit* of Step 1's data-preservation hard rule.

**Rule (SHALL)**: when Step 1 encounters a `[Image: source: <path>]` annotation in the prompt, **`cp` the image to a stable staging path within the SAME tool turn** that first sees the annotation. Do NOT defer to Step 4. The staged path joins Step 4's upload list; the original `~/.claude/image-cache/` path is no longer referenced after Step 1.

**PASTED_IMAGE_PATHS source contract** (as of v2.70.0+): when the agent (Claude Code) sees `[Image: source: <path>]` annotation(s) in the user's prompt (one or more), write one entry per annotation into the `PASTED_IMAGE_PATHS=( … )` line of the block below: the absolute path as the annotation gives it, each in its own single quotes; a `'` inside a path is written `'\''`. An entry that is empty, still the placeholder, or not an absolute path on one line stops the block. The annotation is currently the only authoritative source per the v2.70.0+ Claude Code prompt format — there is no separate enumeration API; the agent reads the prompt text and extracts annotation `source:` values verbatim. (If future Claude Code versions add drag-drop or other attachment annotation forms, this contract may need extension.)

```bash
# Run in the SAME tool turn that first sees the [Image: source: ...] annotation.
# Do NOT split into a separate turn — that's the bug class #112 surfaced.
PASTED_IMAGE_PATHS=('<IMAGE_PATH>')   # one entry per annotation
for src_path in ${PASTED_IMAGE_PATHS[@]+"${PASTED_IMAGE_PATHS[@]}"}; do
  case "$src_path" in ''|[!/]*|*'<'*|*'>'*|*[[:cntrl:]]*) echo "✗ an entry of PASTED_IMAGE_PATHS was not filled in, or is not an absolute path on one line: no image was staged" >&2; exit 1 ;; esac
done
mkdir -p /tmp/idd-issue-attachments

# Track staged paths for Step 4 upload. MUST be declared as array (not string) so
# Step 4 passes each staged path to scripts/attach-upload.py as a --file.
declare -a PASTED_IMAGES_STAGED=()

for src_path in ${PASTED_IMAGE_PATHS[@]+"${PASTED_IMAGE_PATHS[@]}"}; do
  if [ ! -f "$src_path" ]; then
    # Cache already evicted before Step 1 ran (rare — happens in compaction-resumed sessions
    # where the new agent loop runs under a fresh session id, original cache dir is gone).
    # Fallback: ask user to re-provide. Documented in spec as the known failure mode.
    printf '⚠ Pasted-image source %s no longer exists (cache evicted).\n' "$src_path" >&2   # not echo: in zsh it expands a \n of the path
    echo "  Please re-paste the image OR provide a stable path; continuing without this attachment." >&2
    continue
  fi
  # Stage to /tmp via mktemp — collision-safe even under hostile concurrency.
  # mktemp guarantees uniqueness (atomic create-or-fail per POSIX); pre-existing
  # `$(date +%s)_$RANDOM` had ~0.4% collision rate at 1000 tight-loop trials
  # (v2.70.0+ #112 logic-reviewer finding). mktemp closes that channel structurally.
  #
  # macOS BSD mktemp uses 6-X template by default; GNU mktemp accepts the same. Output
  # is the actual unique pathname. The .png extension is appended after mktemp returns
  # to preserve mime detection downstream.
  staged_base=$(mktemp /tmp/idd-issue-attachments/issue_pending_XXXXXX) || {
    printf '✗ mktemp failed — skipping %s\n' "$src_path" >&2
    continue
  }
  staged_path="${staged_base}.png"   # renamed so the .png extension is present
  mv "$staged_base" "$staged_path" && cp "$src_path" "$staged_path" || {
    rm -f "$staged_base" "$staged_path"   # an empty file here would be uploaded in Step 4
    printf '⚠ %s could not be copied (the message above says why); continuing without this attachment.\n' "$src_path" >&2
    continue
  }
  PASTED_IMAGES_STAGED+=("$staged_path")
  printf '→ Staged %s → %s\n' "$src_path" "$staged_path"
done
[ "${#PASTED_IMAGES_STAGED[@]}" -gt 0 ] || echo "→ no image was staged" >&2
```

**Step 4 hand-off contract**: Step 4 MUST pass every path in `PASTED_IMAGES_STAGED[@]` to `scripts/attach-upload.py` as its own `--file`, next to the attachment paths gathered from the other adapters (docx `export_image`, `pdfimages`, …). Shell arrays do not last into another Bash call, so Step 4 writes the paths out in its command.

**Step 4 reference contract**: the `--file` paths are the staged ones in `PASTED_IMAGES_STAGED[@]` (NOT the original `[Image: source:...]` paths). The annotation in the prompt is only the *initial pointer*; the staged copy is the durable artifact.

**Why `/tmp` not in-repo `.claude/.idd/issue-pending/`**: anonymous + system-cleanup-friendly + doesn't pollute version control. The in-repo alternative was considered but rejected per `feedback_lead_minimal` — system housekeeping handles cleanup without policy surface.

**Why not Read-then-Write via Claude Code tools**: Bash `cp` preserves bytes exactly + handles binary efficiently. Read/Write would re-encode through Claude's text channel for binary content.

**Compaction-resumed session edge case**: if the cache was evicted before Step 1 even runs (extreme: long pre-Step-1 turn or session-id rollover), the `[ ! -f "$src_path" ]` check fails — fallback prints a warning + continues without that attachment. User can re-paste in a follow-up.

#### MCP plugin presence pre-flight (v2.54+, #27 fail-fast)

當 source 是 `.docx` / Telegram / Apple Mail / Apple Notes(任一需要 MCP plugin 的類型),Step 1 一開始就 invoke `check-plugin-presence.sh` detect — 缺失則 **fail-fast abort** with structured error message (per #32 absorbed acceptance criteria)。

```bash
SOURCE_TYPE='<SOURCE_TYPE>'   # docx, doc, telegram, apple-mail or apple-notes; pdf, srt, text, pasted-text, md or mixed need no plugin
# #437: defined here, so a missing plugin stops this block with the message itself
abort_source_unsupported() {   # plugin, source, marketplace (format from #32)
  printf '✗ Source detected as %s but `%s` MCP plugin is not installed.

該 source type 需要對應 MCP plugin 才能讀取文字 + 抽圖。

Options:
  1) Install plugin (recommended):
     claude plugin marketplace add PsychQuant/%s
     claude plugin install %s@%s
     # 不知道 marketplace? 跑: claude plugin marketplace list
     # 詳見: plugins/issue-driven-dev/README.md#optional-per-source-type

  2) Convert to another supported format:
     - Save as `.md` or `.txt` then paste content directly
     - Or screenshot then attach as image (如果 主要內容是 figures)

  3) Manual fallback (not recommended for archives):
     paste relevant text into prompt directly

Aborting /idd-issue. Run again after installing or converting.
' "${2}" "${1}" "${3}" "${1}" "${3}" >&2
  exit 1
}
# Source-type → required plugin mapping
case "$SOURCE_TYPE" in
  docx|doc)
    "${CLAUDE_PLUGIN_ROOT}/scripts/check-plugin-presence.sh" psychquant-claude-plugins che-word-mcp || abort_source_unsupported "che-word-mcp" ".docx" "psychquant-claude-plugins" ;;
  telegram)
    "${CLAUDE_PLUGIN_ROOT}/scripts/check-plugin-presence.sh" psychquant-claude-plugins che-telegram-mcp || abort_source_unsupported "che-telegram-mcp" "Telegram chat" "psychquant-claude-plugins" ;;
  apple-mail)
    "${CLAUDE_PLUGIN_ROOT}/scripts/check-plugin-presence.sh" psychquant-claude-plugins che-apple-mail-mcp || abort_source_unsupported "che-apple-mail-mcp" "Apple Mail" "psychquant-claude-plugins" ;;
  apple-notes)
    "${CLAUDE_PLUGIN_ROOT}/scripts/check-plugin-presence.sh" psychquant-claude-plugins che-apple-notes-mcp || abort_source_unsupported "che-apple-notes-mcp" "Apple Notes" "psychquant-claude-plugins" ;;
  pdf|srt|text|pasted-text|md|mixed)
    : ;; # no plugin needed for raw text / markdown / pasted text+paths
  *)
    echo "✗ SOURCE_TYPE was not filled in, or is no source type: '$SOURCE_TYPE' (docx, doc, telegram, apple-mail, apple-notes, pdf, srt, text, pasted-text, md or mixed)" >&2; exit 1 ;;
esac
echo "→ source type: $SOURCE_TYPE"
```

**Why fail-fast not silent fallback** (per #27 + #32 absorbed):
- Silent fallback (e.g. "讓使用者手動處理") 讓使用者誤以為 IDD **不支援**該格式,而非少裝 plugin
- Explicit error + 3 options 把責任 explicit 還給使用者,各 source-type 統一格式建立 mental model

**Bypass**: `IDD_SKIP_PLUGIN_CHECK=1` env var 跳過 detect(同 #34 generic helper escape hatch)。

#### Telegram source 專屬流程（最常見且最容易漏的）

當原始描述中含 `chat_id` / Telegram URL / `@username` 引用時，**強制**走以下流程，不問：

1. **列出 chat 中所有有 attachment 的訊息**（`get_chat_history` 抓最近 N 條，掃 `media_type` 不為 null 的）
2. **每則用 `download_message_media` 下載**到 session 暫存目錄（`mktemp -d`），把回傳的 `path` 交給 Step 4。參數、deferred 工具要先載入定義、暫存位置，都照 [`rules/process-attachments.md`](../../rules/process-attachments.md)〈外部來源帶來的檔案〉
3. **只有呼叫失敗才進 fallback**：明確列出**每個檔案是什麼**（時間戳 + sender + caption + 推測檔名）與工具回傳的失敗原因，請使用者用 Telegram client 各別存到指定路徑，skill 等待後接手 Step 4
4. **絕對不可省略 fallback 提示**——靜默跳過 = 違反保留鐵律

```bash
# Fallback 提示模板（download_message_media 呼叫失敗時；FAIL_REASON 是工具回傳的錯誤訊息）
echo "Telegram source 含 ${N} 個附件，下載失敗：${FAIL_REASON}"
echo "請手動操作:"
echo ""
echo "  1) 開啟 Telegram → 對話 ${chat_id}"
echo "  2) 找到以下訊息並 Save As 到指定路徑:"
echo ""
for att in ${ATTACHMENTS[@]+"${ATTACHMENTS[@]}"}; do
  echo "     [${att.timestamp}] ${att.sender}: ${att.caption_preview}"
  echo "       → 存成 /tmp/idd-issue-attachments/${att.suggested_filename}"
done
echo ""
echo "  3) 全部存好後告訴我「ok」，skill 會接手 Step 4"
```

### Step 1.7: Seed from a Discussion（`--from-discussion`，v2.95+，#221）

**僅當 `--from-discussion <url|number>` 存在**才執行。GitHub Discussions 是 Issues 之外的真實 intake channel；本 step 把一則 Discussion 轉成 well-documented issue 的**種子**，但**絕不自動建 issue** — flag 本身就是顯式人為呼叫（no-auto-file 契約）。契約 + GraphQL 的 single source 是 [`references/discussions-intake.md`](../../references/discussions-intake.md)。

1. **Fetch**：以 reference 的 single-discussion query 讀 title / body / url / author / category / `answerChosenAt` / node `id`（回文用）
2. **已答警示**：`answerChosenAt != null` → 印 warning「此 discussion 已有選定答案（可能已解決）」但**不擋**（人已顯式指名，人判斷）
3. **Seed 草稿 body**：開頭插入 `## Provenance` 段 — Discussion URL + author + category + **opening post 的 verbatim blockquote**；title 預設沿用 discussion title（Step 2 可改）。**引用由指令產生，不逐行手打（#372）**：照 reference「引用由指令產生」一節，把 opening post 過 `sed -e 's/^/> /' -e 's/^> $/>/'` 寫進 `$DISC_QUOTE_FILE`。opening post 是第三方文字，漏掉一行的 `>` 就可能讓 gate 讀不到這張 issue 自己的 `### Blocking`
4. **正常 pipeline**：其餘照 Step 2 起流程走（type / priority / privacy gate / gh-egress）— seeding 不繞過任何既有 gate
5. **Back-reference 回文（建案成功後）**：draft 回文 `Filed as <issue-url> — follow-up there.`，**draft-and-confirm**：
   - **attended**：AskUserQuestion 確認 → 才跑 reference 的 `addDiscussionComment` mutation
   - **unattended**：**絕不 auto-post** — 草稿印在 Step 5 report 標 `suggested reply (not posted)`，人事後自行貼

### Step 2: 蒐集資訊

缺少的話詢問使用者：

1. **Title** — 一句話描述問題
2. **Type** — bug / feature / refactor / docs / meeting（`meeting` = 使用者驅動的審議 / 決策工作，不是 code change — 走專屬的 diagnose Strategy / plan skip-chain / decision→action closing，見 [`rules/sdd-integration.md`](../../rules/sdd-integration.md) 與 idd-diagnose Step 3.5）
3. **Priority** — P0（立即）/ P1（本週）/ P2（排程）/ P3（有空再做）。Priority 不對應 label：Step 3 的 create 不帶 priority label。要帶時照 Step 3「Label 規則」，經 `--label` 交給 `issue-labels.py` 檢查
4. **Description** — 問題描述（bug: 重現步驟 + expected + actual；feature: 需求 + 目的；meeting: 議題 + 待決策點）
5. **Stakeholders（v2.32.0+，可選）** — 若需要在 issue body 中 tag 人，使用 `--mention <login>[,<login>...]` flag 或自然語言（"tag X"）。**任何 @xxx 必走 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md) 5 步協定**（gh api → fuzzy match → AskUserQuestion fallback → @login 不用 display name → post 前 verify）。違反 = 通知錯人，不可逆。派送時把 resolved logins 帶進 `gh-egress.sh --mention-attested <login1,login2>`（#117 unconditional mention net）；非 mention 的附帶 `@xxx` token 一律 backtick-escape。
   實作：resolution 完成後設 `MENTION_ATTESTED="login1,login2"`（無 mention 時留空 — 模板的 `${MENTION_ATTESTED:+...}` 條件式自動省略 flag）。

#### Step 2.0.5: Title sanitization (v2.46.0+, P9 follow-up of #1)

不論 title 來源（user 輸入、文件 mining、`idd-verify` follow-up triage、其他 skill caller），post 前**必須**做以下 sanitization：

- **Length cap**: 200 chars (GitHub issue title 上限約 256;留 buffer 給後續編輯)
- **Strip control chars except space**: `tr -cd '[:print:]\t '`(去掉 `\n`、`\r`、零寬字元、bidirectional override 等;`\t` → 空白由下一步處理)
- **Collapse whitespace**: `tr -s '\t ' ' '`(多個空白 → 單一空白;tab → space)
- **Trim leading / trailing whitespace**

```bash
sanitize_title() {
  local raw="${1}"
  printf '%s\n' "$raw" \
    | tr -cd '[:print:]\t ' \
    | tr -s '\t ' ' ' \
    | sed -E 's/^ +//; s/ +$//' \
    | cut -c1-200
}
TITLE=$(sanitize_title "$RAW_TITLE")
```

**為什麼集中在 idd-issue 而非各 caller**:`idd-verify` follow-up triage、`idd-implement` sister-bug sweep、`idd-close` orphan-mention scan 全部 forward title 給 idd-issue。Sanitization 集中在 issue creation 邊界,所有 caller 都受惠;違反者唯一防線。

**警告 (不阻擋)**:若發現 RTL/LTR override(U+202D-U+202E)、zero-width chars(U+200B-U+200D)、homoglyphs(`а` Cyrillic vs `a` Latin)被 strip,echo `⚠ stripped suspicious chars from title` 提示 user 重審。

### Step 2.6: Resolve Mentions（v2.32.0+）

若 Step 2 蒐集到的 description 含 `@xxx` token，或使用者下了 `--mention` flag：

```bash
OWNER=$(printf '%s\n' "$GITHUB_REPO" | cut -d/ -f1)
REPO=$(printf '%s\n' "$GITHUB_REPO" | cut -d/ -f2)
# Same scratch dir as rules/tagging-collaborators.md — this file is a gate
# decision input, so it follows the protocol's own path convention rather than
# keeping a divergent copy.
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
# `[...]` and `--paginate`, and both matter for the same reason: the consumer
# below runs `jq -e ".[] | select(.login == ...)"` on this file.
#
# Without the brackets `--jq` emits a STREAM of objects, so `.[]` iterates the
# FIELDS of each one and `select` asks a STRING for `.login` — a type error, rc=5,
# and EVERY legitimate mention refused. The MENTION_ATTESTED path shipped last
# round could not work for anyone.
#
# Without `--paginate`, collaborator 31 and onward simply are not in the file, and
# the gate aborts the post naming a real collaborator as unverified.
gh api repos/$OWNER/$REPO/collaborators --paginate --jq '[.[] | {login, name}]' \
  | jq -s 'add // []' > "$TAG_DIR/collaborators.json"
```

接 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md) Step 3-5。Post 前 grep `@\w+` 全部 cross-check，未驗證 token = abort。

### Step 2.5: Re-resolve target with content predicates(Phase 2A)

**只有當 Step 0.5 的選擇是 implicit(走 Step 0.5.C predicate pre-resolve 或 fall-through 到 `github_repo`)時才執行。** 使用者明確選的(--target / ask_each_time menu)直接 lock,跳過 re-resolve。

```
context_full = context_step05 ∪ {
  title:    $TITLE,
  type:     $TYPE,
  labels:   $LABELS,
  priority: $PRIORITY,
  body:     $DESCRIPTION
}

# 重掃 groups + candidates,這次所有 predicate 都可以評估
new_match_group = first(g in config.groups where evaluate(g.when, context_full))
new_match_cand  = first(c in config.candidates where evaluate(c.when, context_full))
new_match = new_match_group or new_match_cand

# 若新匹配 != Step 0.5 的 tentative_default → 詢問使用者
if new_match exists AND new_match != tentative_default:
    AskUserQuestion(
      question = "Title/labels match {new_match.label} better than {tentative_default}. Switch?",
      options = [
        {label: "Yes, switch to {new_match.label}",  description: "..."},
        {label: "No, keep {tentative_default}",      description: "..."}
      ]
    )
    if user picks Yes → 切換到 new_match
```

**為什麼**:有些 routing 規則只能用內容判斷,例如「title 含 plugin / mcp / skill 的 issue 應該送到 plugin marketplace repo」。Step 0.5 時還沒蒐集資訊,只能先用 path 預設;Step 2 拿到 title 後才能精準路由。

**不打擾原則**:
- 只在 `tentative_default` 和 `new_match` **不同**時才問
- 已是 explicit choice(--target / ask_each_time)→ 不問
- 沒新匹配,或新匹配等於 tentative → 不問

### Step 3: 建立 Issue

根據 Step 0.5 / Step 2.5 解析結果 + flag,分三種情境:

- **Single repo 模式**(常見) → 直接 `gh issue create` 到 `$GITHUB_REPO`,如下方範例
- **Group 模式**(`tentative_default` 或 user 選擇是 group,或 fork-aware 選了 Both) → 走 Step 3.G
- **Bundle 模式**(任一 `--parent` / `--blocked-by` / `--bundle-mode` flag set,v2.52.0+) → 走 Step 3.B 在 Single repo 模式之上補強;與 Group 模式**互斥**(同時 set → refuse)

#### Label 規則：建立前每個 label 都先對 repo 檢查（#439）

`gh issue create --label X` 與 gh-egress 的 REST 寫入，遇到 repo 裡不存在的 label 都會拒絕整個 create，issue 不會建立。GitHub 的預設 label 有 `bug`、`enhancement`、`documentation`，沒有 `feature`、`refactor`、`docs`、`meeting`。所以 3.A 與 3.G 的每一個 create 都先跑 `scripts/issue-labels.py resolve`，只帶它印出來的 label。

Type 對應的 label 名稱是封閉列舉，只有這五列，不得依性質相似類推別的名稱。每一列由左到右試，帶第一個存在的：

| Type | 依序試的 label |
|------|----------------|
| bug | `bug` |
| feature | `feature`、`enhancement` |
| refactor | `refactor` |
| docs | `docs`、`documentation` |
| meeting | `meeting` |

- 一列的名稱都不存在：這張 issue 不帶 type label，照常建立。`issue-labels.py` 在 stderr 印一行 `⚠ labels: …`，寫出少了哪個 label。不問人，也不自動建立 label。
- 查詢失敗（網路、權限、rate limit）不算「不存在」：那個 label 不帶，stderr 那一行寫的是查詢失敗。
- Type 以外要帶的 label（`P0`–`P3`、自訂的）加 `--label <名稱>` 交給同一個指令，存在才帶。
- `issue-labels.py` 本身跑不起來：不帶任何 label，照常建立，stderr 印 `⚠ labels could not be checked`。
- Step 5 的報告列出實際帶上的 label；有 label 沒帶上時，把那幾行 `⚠ labels` 的內容寫進報告。
- group 模式的每個 repo 各查一次：primary 與每個 tracking repo 的 label 不一定相同。
- `--bundle-mode` 的 `epic` label 用它自己的檢查（3.B），不走這裡。

#### 3.A — Single repo creation

兩段放在同一次 Bash 呼叫裡跑：先組 body，再建立。shell 變數不會留到下一次工具呼叫（#414）。

```bash
BODY="$(cat <<'EOF'
## Problem

> **Original text**:
> 「...exact original text...」
> — Source: {source}

{Plain language interpretation}

## Type
{bug / feature / refactor / docs / meeting}

## Expected
...

## Actual
...

## Impact
...
EOF
)"
```

```bash
# egress via privacy-scrubbing choke-point wrapper (Step 0.6 / #202) — never raw `gh issue create`
# Capture the URL and check the number (#412). On every failure — gh's own error, a missing label, a
# gh-egress refusal (exit 10-15) — stdout is empty, so an unchecked capture became NUMBER="" and Step 3.6
# tagged `idd--baseline`. Reset first, so a number left over from an earlier step cannot survive a failure.
# Messages go to stderr: bundle mode captures this block's stdout (CHILD_NUM=$(…), #359).
NUMBER=""; NEW_ISSUE_NUMBER=""
# #439: every label is checked against the repository before the create (「Label 規則」above). `resolve` prints the
# labels that exist, one per line, and says on stderr which ones it left out; a missing label never fails the create.
LABEL_ARGS=()
if LABELS=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-labels.py" resolve --repo "$GITHUB_REPO" --type "$TYPE"); then :; else
  echo "⚠ labels could not be checked (issue-labels.py exit $?) — creating the issue without labels" >&2; LABELS=""
fi
while IFS= read -r LABEL_LINE; do
  [ -z "$LABEL_LINE" ] || LABEL_ARGS+=(--label "$LABEL_LINE")
done <<LABELS_EOF
$LABELS
LABELS_EOF
# `if`: under `set -e` a failing capture would end the shell before CREATE_RC is read, and the warning below is lost
if URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create \
  --repo "$GITHUB_REPO" \
  --title "$TITLE" \
  --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"} \
  --body "$BODY" \
  ${LABEL_ARGS[@]+"${LABEL_ARGS[@]}"}); then CREATE_RC=0; else CREATE_RC=$?; fi
URL="${URL%$'\r'}"   # a CR from a CRLF-printing gh would make the number non-numeric
# only the one line `https://github.com/<this repository>/issues/<number>` is a created issue; GitHub compares the
# repository name without regard to case, and everything after the prefix must be the number and nothing else
URL_LC=$(printf '%s' "$URL" | tr '[:upper:]' '[:lower:]'); PREFIX_LC=$(printf 'https://github.com/%s/issues/' "$GITHUB_REPO" | tr '[:upper:]' '[:lower:]')
case "$URL_LC" in "$PREFIX_LC"*) NUMBER="${URL:${#PREFIX_LC}}" ;; *) NUMBER="" ;; esac
case "$NUMBER" in ''|0*|*[!0-9]*) NUMBER="" ;; esac
if [ "$CREATE_RC" -ne 0 ] && [ -n "$NUMBER" ]; then
  # an issue URL and a failure together: the issue may exist — a blind retry would file a duplicate
  echo "✗ gh-egress exited $CREATE_RC after printing $URL — the issue may exist; check it before re-running (stopping: Step 3.5 onward does not run)" >&2
  NUMBER=""; exit 1
fi
if [ -z "$NUMBER" ] && [ "$CREATE_RC" -eq 0 ]; then
  # it reported success, but what it printed is not an issue URL of this repository: it may exist
  printf '✗ gh-egress succeeded but printed %s, not an issue URL of %s — the issue may exist; check it before re-running (stopping: Step 3.5 onward does not run)\n' "$(printf '%s' "$URL" | head -3 | tr '\n' ' ')" "$GITHUB_REPO" >&2
  exit 1
fi
if [ -z "$NUMBER" ] && printf '%s\n' "$URL_LC" | grep -qF "$PREFIX_LC"; then
  # a failure, and an issue URL of this repository among what it printed: the issue may exist
  echo "✗ gh-egress exited $CREATE_RC and printed an issue URL of $GITHUB_REPO among other output — the issue may exist; check it before re-running (stopping: Step 3.5 onward does not run)" >&2
  exit 1
fi
if [ -z "$NUMBER" ]; then
case "$CREATE_RC" in
  1[0-5]) # gh-egress refused before it sent anything (exit 10-15): no issue was created
    echo "✗ issue was not created (gh-egress refused it, exit $CREATE_RC; its message is above) — stopping: Step 3.5 onward (labels, baseline tag, attachments, Clarity) does not run" >&2 ;;
  *)      # gh itself failed: the request may have reached GitHub and only the answer was lost
    echo "✗ no issue URL came back (gh-egress exit $CREATE_RC; its message is above) — the issue may or may not exist; check $GITHUB_REPO before re-running (stopping: Step 3.5 onward does not run)" >&2 ;;
esac
exit 1
fi
NEW_ISSUE_NUMBER="$NUMBER"   # the name Step 4.6 reads
echo "→ created $URL" >&2
printf '%s\n' "$NUMBER"   # the one line on stdout: bundle mode takes the number of a child from it (CHILD_NUM=$(…))
```

建立失敗就停在這裡，Step 5 回報失敗原因（gh-egress 已把 gh 的訊息或拒絕原因印在上面）；之後的 Step 3.5～4.6 都需要一個真的 issue 號（#412）。

**`--from-discussion`（#372）**：`## Provenance` 裡的原文引用**不重打**，接 Step 1.7 產生的檔案。shell 變數不會留到下一次工具呼叫：先把 `DISC_QUOTE_FILE` 設回 Step 1.7 印出的路徑，與下面的區塊放在同一次呼叫裡。讀不到檔案就不建立 issue；再驗檔案每一行仍以 `>` 開頭，然後組 body。這一段取代上面組 body 的區塊，後面在同一次呼叫裡接上面的建立區塊（URL 擷取與號碼檢查照舊，#412）：

```bash
[ -r "${DISC_QUOTE_FILE:-}" ] || { echo "✗ no provenance quote file (DISC_QUOTE_FILE='${DISC_QUOTE_FILE:-}') — give the path Step 1.7 printed, or make the quote again; not filing" >&2; exit 1; }
if grep -qv '^>' "$DISC_QUOTE_FILE"; then echo "✗ provenance quote has a line without the leading > — not filing" >&2; exit 1; fi
# PROVENANCE_SOURCE_LINE = reference 格式裡以「> Source:」開頭的那一行
BODY="$(
  # the label line is part of the quote (no blank line after it), so /idd-edit --correct protects the post (#410)
  printf '## Provenance\n\n%s\n\n> **原文（opening post，逐字）**：\n' "$PROVENANCE_SOURCE_LINE"
  cat "$DISC_QUOTE_FILE"
  printf '\n'
  cat <<'EOF'
## Problem
{其餘段落照上面的模板}
EOF
)"
```

> **CRITICAL**: 來自文件的 issue **必須**逐字引用原文。AI 摘要會失真，原文是唯一不會漂移的東西。

> **CRITICAL**: 所有原文引用**必須**使用 blockquote（`>`）格式。不論出現在 issue body 或 comment 中，只要是逐字引用的原文，都要用 `>` 包住整段。這是審計軌跡，必須在視覺上與分析/解讀明確區分。

> **數學公式格式**：GitHub 支援 `$...$`（inline）和 `$$...$$`（display）。含底線的程式變數名**不放 math mode**，改用 backtick code。混合寫法：`$R_I = J \cdot$` `` `mse_info` ``。

#### 3.B — Bundle flags(`--parent` / `--blocked-by` / `--bundle-mode`,v2.52.0+)

任一 bundle flag set 時走這條路徑。完整 spec / edit algorithm / fallback chain / partial failure 處理見 [`references/bundle-flags.md`](../../references/bundle-flags.md);本節是 inline reference。

##### Pre-flight Gates(必須先過)

```bash
# 3.B 的訊息一律寫 stderr（#359）：--bundle-mode 用 CHILD_NUM=$(…) 擷取 stdout，
# 印在 stdout 的拒絕訊息會被吃掉，還會被當成 child 編號往下傳。

# the word none for a flag that was not given
GITHUB_REPO='<OWNER/REPO>'
RESOLVED='<OWNER/REPO or group:NAME>'; BUNDLE_MODE='<ordered, unordered or none>'; PARENT_NUM='<N or none>'; BLOCKED_BY_LIST='<N,N2 or none>'
for v in "$RESOLVED" "$BUNDLE_MODE" "$PARENT_NUM" "$BLOCKED_BY_LIST"; do
  case "$v" in ''|*'<'*|*'>'*) echo "✗ refuse: a value of the bundle checks was not filled in: '$v' (none for a flag that was not given)" >&2; exit 1 ;; esac
done
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" repo="$GITHUB_REPO" || exit 1
case "$RESOLVED" in group:?*) ;; *) python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" repo="$RESOLVED" || exit 1 ;; esac
case "$BUNDLE_MODE" in
  ordered|unordered) ;;
  none) BUNDLE_MODE="" ;;
  *) echo "✗ refuse: BUNDLE_MODE is ordered, unordered or none, not '$BUNDLE_MODE'" >&2; exit 1 ;;
esac
if [ "$PARENT_NUM" = none ]; then PARENT_NUM=""; else python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$PARENT_NUM" || exit 1; fi
[ "$BLOCKED_BY_LIST" != none ] || BLOCKED_BY_LIST=""

# Gate 1:Bundle 與 Group 模式互斥
if [[ -n "$BUNDLE_MODE" && "$RESOLVED" == group:* ]]; then
  { echo "✗ refuse: --bundle-mode 和 group mode 互斥"
    echo "  group mode 已 implicitly 表達多 issue + cross-link;"
    echo "  bundle 是同 repo parent-child + dependency,語意不同。請選一個。"; } >&2
  exit 1
fi

# Gate 2:--parent 必須在同 repo
if [[ -n "$PARENT_NUM" ]]; then
  # REST: `gh issue view` has no `repository` field (#774). repository_url is the repository the issue is in now, so a
  # transferred issue names its new one; a pull request is no parent
  PARENT_REPO=$(gh api "repos/$GITHUB_REPO/issues/$PARENT_NUM" \
    --jq 'if .pull_request then "a pull request" else (.repository_url | sub("^.*/repos/"; "")) end' 2>/dev/null) || PARENT_REPO=""
  if [[ "$PARENT_REPO" != "$GITHUB_REPO" ]]; then
    { echo "✗ refuse: parent #$PARENT_NUM 在 '$PARENT_REPO',target repo 是 '$GITHUB_REPO'"
      echo "  Bundle mechanism is same-repo only."
      echo "  跨 repo coordinated issues 用 'groups' 機制,見 CLAUDE.md § Configuration § groups"; } >&2
    exit 1
  fi
fi

# Gate 3:--blocked-by 的每個值都必須是正整數（#359）
# 在建 child 之前檢查，壞的值不會留下一個建到一半的 child。
# 逐一用參數展開切開，不經未加引號的 $(…)：不做 word splitting、不做 pathname expansion；
# 以 - 開頭的值在這裡就被擋下，不會被 gh 當成選項。重複的目標只留第一個，
# 所以 Layer 2 的 blockquote、Layer 3 的 parent entry 都不會重複。
# >>> blocked-by-gate
BLOCKED_TARGETS=""                 # 已驗證、已去重，空白分隔，例："50 51"
BLOCKED_BY_LIST_FORMATTED=""       # 給 parent entry 用，例："#50, #51"
BLOCKED_TARGETS_OF="${BLOCKED_BY_LIST:-}"   # 這份結果是從哪個清單算出來的；handler 用它確認沒有拿到別的 child 的
if [[ -n "$BLOCKED_BY_LIST" ]]; then
  BB_REST="${BLOCKED_BY_LIST},"
  while [[ -n "$BB_REST" ]]; do
    M="${BB_REST%%,*}"; BB_REST="${BB_REST#*,}"
    M="${M#"${M%%[! ]*}"}"; M="${M%"${M##*[! ]}"}"      # 去掉逗號兩側的空白
    case "$M" in
      ''|0*|*[!0-9]*)
        echo "✗ refuse: --blocked-by 的每個值必須是正整數，拿到的是 '${M}'" >&2
        exit 1 ;;
    esac
    case " $BLOCKED_TARGETS " in
      *" $M "*) ;;                                     # 重複的目標
      *) BLOCKED_TARGETS="${BLOCKED_TARGETS:+$BLOCKED_TARGETS }$M"
         BLOCKED_BY_LIST_FORMATTED="${BLOCKED_BY_LIST_FORMATTED:+$BLOCKED_BY_LIST_FORMATTED, }#$M" ;;
    esac
  done
fi
# <<< blocked-by-gate
echo "→ bundle checks passed: BLOCKED_TARGETS='$BLOCKED_TARGETS' BLOCKED_TARGETS_OF='$BLOCKED_TARGETS_OF' BLOCKED_BY_LIST_FORMATTED='$BLOCKED_BY_LIST_FORMATTED'" >&2
```

區塊停下就沒有建立任何 issue：照它的訊息改參數或填好值再跑。通過時最後一行印出 handler 要用的三個值，照原樣帶進下面的區塊：`--parent` 用 `BLOCKED_BY_LIST_FORMATTED`，`--blocked-by` 用 `BLOCKED_TARGETS` 與 `BLOCKED_TARGETS_OF`（這份結果屬於哪個清單）。ordered 模式的每個 child 各跑一次。

##### `--parent <N>` Handler(child 建完後 PATCH parent body)

走完 3.A 建好 child(`$CHILD_NUM`)後執行:

```bash
# >>> parent-handler
# 0. child 編號必須是正整數（#359）：bundle-mode 把上一步的 stdout 當成編號傳進來
case "$CHILD_NUM" in
  ''|0*|*[!0-9]*) echo "✗ abort: --parent 需要 child 的編號，拿到的是 '${CHILD_NUM}'" >&2; exit 1 ;;
esac

# 1. 抓 parent body
# 讀不到就不寫（#833）：接上一列再寫回，會把 parent 的整份正文蓋掉。看結束碼；正文是空的照寫。
PARENT_BODY=$(gh issue view "$PARENT_NUM" --repo "$GITHUB_REPO" --json body --jq '.body') \
  || { echo "✗ 讀不到 parent #${PARENT_NUM} 的正文（原因見上）：沒有把 #${CHILD_NUM} 加進去，parent 沒有動。#${CHILD_NUM} 已經建立，在報告寫明" >&2; exit 1; }

# 2. Idempotency check:scan #N references in existing task list
if printf '%s\n' "$PARENT_BODY" | grep -qE "^- \[[ x]\] #${CHILD_NUM}\b"; then
  echo "→ #${CHILD_NUM} already in parent #${PARENT_NUM} task list, skip (idempotent)" >&2
else
  # 3. 找第一個連續 task list 段落,append `- [ ] #child`(若 --blocked-by 同時 used,加註解)
  ENTRY="- [ ] #${CHILD_NUM}"
  if [[ -n "$BLOCKED_BY_LIST_FORMATTED" ]]; then
    ENTRY="${ENTRY} (blocked by ${BLOCKED_BY_LIST_FORMATTED})"  # Gate 3 算好的，已去重，e.g. "(blocked by #50, #51)"
  fi

  # Algorithm: append to first contiguous "- [ ]"/"- [x]" section, OR append fresh `## Children` anchor
  NEW_BODY=$(append_to_task_list "$PARENT_BODY" "$ENTRY")

  # >&2：wrapper 最後 exec `gh issue edit`，會把 issue URL 印到 stdout（#359）
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$PARENT_NUM" --repo "$GITHUB_REPO" --body "$NEW_BODY" --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"} >&2
fi
# <<< parent-handler
```

> **Edit algorithm 細節** — 演算法在 `references/bundle-flags.md § Edit Algorithm` 有完整定義:找第一個連續 `- [ ]`/`- [x]` 區段 → scan `#child` reference → append-if-absent → fallback `## Children` anchor。重複呼叫保證 idempotent。

##### `--blocked-by <M>[,<M2>...]` Handler(三層 fallback chain)

走完 3.A 建好 child 後,**三層全部執行**:

```bash
# >>> blocked-by-handler
# 目標清單 BLOCKED_TARGETS 來自 Pre-flight 的 Gate 3，每個 child 各跑一次：bundle 的 ordered 模式給每個 child
# 自己的 --blocked-by。沒有替這個清單跑過就停下，不悄悄少寫，也不用上一個 child 的清單。
if [[ "${BLOCKED_TARGETS_OF-}" != "${BLOCKED_BY_LIST:-}" ]]; then
  echo "✗ abort: --blocked-by '${BLOCKED_BY_LIST:-}' 還沒有經過 Gate 3（手上的結果是 '${BLOCKED_TARGETS_OF-}' 的）：先替這個 child 跑 Gate 3，再跑這一段" >&2; exit 1
fi
# child 編號必須是正整數（#359）。
case "$CHILD_NUM" in
  ''|0*|*[!0-9]*) echo "✗ abort: --blocked-by 需要 child 的編號，拿到的是 '${CHILD_NUM}'" >&2; exit 1 ;;
esac

# Layer 2:Body blockquote 標註(無條件,先做)
# 換行用 $'\n'：雙引號裡的 \n 在 bash 不會變成換行，寫出去的是字面上的兩個字元（#359）。
# body 裡已經有的 `> Blocked by #M`（整行相同）不再加，重跑不會多出一行。
# 下面的 $(… | tr ' ' '\n') 只展開 Gate 3 驗過的純數字，沒有東西可以被 glob。
# 正文在這裡重讀，只在前面接上去：用建立當時的正文整份寫回，會蓋掉之後的編輯（#833）。讀不到就略過這一層並回報。
if CHILD_BODY=$(gh issue view "$CHILD_NUM" --repo "$GITHUB_REPO" --json body --jq '.body'); then
  BLOCKED_BLOCKQUOTE=""
  for M in $(printf '%s' "$BLOCKED_TARGETS" | tr ' ' '\n'); do
    if printf '%s\n' "$CHILD_BODY" | grep -qxF "> Blocked by #${M}"; then continue; fi
    BLOCKED_BLOCKQUOTE="${BLOCKED_BLOCKQUOTE}> Blocked by #${M}"$'\n'
  done
  if [[ -n "$BLOCKED_BLOCKQUOTE" ]]; then
    # >&2：wrapper 最後 exec `gh issue edit`，會把 issue URL 印到 stdout（#359）
    bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$CHILD_NUM" --repo "$GITHUB_REPO" --body "${BLOCKED_BLOCKQUOTE}"$'\n'"${CHILD_BODY}" --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"} >&2
  fi
else
  echo "⚠ 讀不到 #${CHILD_NUM} 的正文（原因見上）：沒有寫進 Blocked by 標註，正文沒有動。在報告寫明" >&2
fi

# Layer 1:GraphQL native dependency(嘗試,失敗不 abort)
# Mutation 是 addBlockedBy(input:{issueId, blockingIssueId})——GitHub 現行 schema 裡的名稱（#353）。
# GitHub 的錯誤原樣印出，不猜原因。v2.52.0 起這裡用的名稱不在現行 schema 裡，錯誤又被丟進
# /dev/null、改印三個寫死的猜測原因；據此判斷，原生依賴應從未建立過。
# 這一層的訊息一律走 stderr：bundle-mode 用 CHILD_NUM=$(…) 擷取 stdout，訊息若走 stdout 會被吃掉，
# 還會被當成下一個 child 的 --blocked-by 值。Layer 2 與 --parent 的輸出也都導到 stderr（#359）。
# node ID 查不到就不送 mutation（#359）：空的 ID 照送的話，警告印出來的是 GitHub 對空 ID 的錯誤，
# 看不出其實是 #M 不存在或 gh 暫時失敗。查不到 child 的 ID 時整層略過；查不到某個目標的，
# 印出 gh 的原話、略過那一個、繼續下一個。ID 是單一個字串，含空白的輸出一律當成沒查到。
if ! CHILD_NODE_ID=$(gh issue view "$CHILD_NUM" --repo "$GITHUB_REPO" --json id --jq '.id' 2>&1) || [[ -z "$CHILD_NODE_ID" || "$CHILD_NODE_ID" == *[[:space:]]* ]]; then
  { echo "⚠ 查不到 #${CHILD_NUM} 的 node ID，略過原生依賴（Layer 1）。gh 回傳："
    printf '%s\n' "$CHILD_NODE_ID" | sed 's/^/    /'; } >&2
  BLOCKED_TARGETS_L1=""
else
  BLOCKED_TARGETS_L1="$BLOCKED_TARGETS"
fi
for M in $(printf '%s' "$BLOCKED_TARGETS_L1" | tr ' ' '\n'); do
  if ! M_NODE_ID=$(gh issue view "$M" --repo "$GITHUB_REPO" --json id --jq '.id' 2>&1) || [[ -z "$M_NODE_ID" || "$M_NODE_ID" == *[[:space:]]* ]]; then
    { echo "⚠ 查不到 #${M} 的 node ID，略過這個目標的原生依賴。gh 回傳："
      printf '%s\n' "$M_NODE_ID" | sed 's/^/    /'; } >&2
    continue
  fi
  # ID 用 -f（字串）不用 -F：-F 對 @ 開頭的值會去讀本機檔案，而失敗時這段輸出會原樣印出。
  if GQL_OUT=$(gh api graphql -f query='
    mutation($i:ID!,$b:ID!){addBlockedBy(input:{issueId:$i,blockingIssueId:$b}){issue{number}}}
  ' -f i="$CHILD_NODE_ID" -f b="$M_NODE_ID" 2>&1); then
    :   # 原生依賴已建立
  elif printf '%s' "$GQL_OUT" | grep -qF 'Target issue has already been taken'; then
    # 依賴已存在：同一個目標重複出現（例如 --blocked-by 50,50），或已由他處建立。
    # GitHub 回 rc=1 與這句訊息，狀態不變（2026-10-02 實測），所以不算失敗、不印警告。
    # 只比對這一整句：其他 "has already been taken" 是別的驗證失敗，照常警告。
    # 判讀依據是 GitHub 的原句，所以把那一句一起印出來。
    { echo "→ #${CHILD_NUM} ← #${M}：視為原生依賴已存在。GitHub 回傳："
      printf '%s\n' "$GQL_OUT" | grep -F 'Target issue has already been taken' | head -n 1 | sed 's/^/    /'; } >&2
  else
    { echo "⚠ GraphQL addBlockedBy #${CHILD_NUM} ← #${M} 失敗。GitHub 回傳："
      printf '%s\n' "$GQL_OUT" | sed 's/^/    /'; } >&2
  fi
done

# Layer 3:Parent task list annotation(僅 --parent co-used 時)
# 已由上面 --parent handler 的 ENTRY 計算邏輯處理(若 BLOCKED_BY_LIST set,task list entry 含 `(blocked by ...)`)
# <<< blocked-by-handler
```

> **三層全執行 vs 階層式 fallback** — 詳見 `references/bundle-flags.md § Fallback Chain`。Layer 2 在所有情境下執行(可讀性最高);Layer 1 只是錦上添花(GitHub UI native warning);Layer 3 只在 `--parent` 同時 used 時才有意義。

##### `--bundle-mode <ordered|unordered>` Handler(orchestration)

當 `--bundle-mode` set 且 input 含 ≥2 個 item:

```bash
# 0. 驗證 item 數量
if [[ ${#ITEMS[@]} -lt 2 ]]; then
  echo "✗ refuse: --bundle-mode 需要 ≥2 個 item;單一 item 用 idd-issue 不帶 flag"
  exit 1
fi

# 1. 建 epic parent(用 bundle-level title;若 input 沒 epic title 則 AskUserQuestion 索取)
# `epic` 不是 repo 預設 label:先驗存在才帶,與 Step 3.5 的 label_exists 同一個 REST 精確查詢(#411、#806)。
# 結束碼 1 是不存在,其他非 0 是沒查成;兩者都不帶 label 建 epic 並明講 — `create --label <不存在>` 會整個失敗,也不 blind add(#356)。要這個 label → 走 Step 3.5 的 auto-create(Safeguard 1)後再 add。
# 空陣列一律寫成 ${a[@]+"${a[@]}"}:macOS 內建的 bash 3.2 在 `set -u` 下把空陣列的 "${a[@]}" 當成未設定的變數(#785)。
EPIC_LABEL_ARGS=()
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-labels.py" exists --repo "$GITHUB_REPO" -- epic && EPIC_RC=0 || EPIC_RC=$?
if [ "$EPIC_RC" = 0 ]; then
  EPIC_LABEL_ARGS=(--label "epic")
elif [ "$EPIC_RC" != 1 ]; then
  echo "⚠ Label 'epic' 沒有查成(issue-labels.py 結束碼 $EPIC_RC,原因見上)— epic issue 不帶 label 建立" >&2
else
  echo "⚠ Label 'epic' 不存在於 $GITHUB_REPO — epic issue 不帶 label 建立(不 blind add;要 label 走 Step 3.5 auto-create)" >&2
fi
# 正文由 script 產生（#357）：第一行是 `**Phase**: tracking`，repo 沒有 `epic` label 時 Epic 仍認得出是 tracker；最後一行是 `## Children`。
EPIC_BODY_FILE=$(mktemp) && python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tracker-check.py" epic-body --count "${#ITEMS[@]}" --mode "$BUNDLE_MODE" > "$EPIC_BODY_FILE" \
  || { echo "✗ abort: 產不出 Epic 的正文(--bundle-mode '${BUNDLE_MODE}'、${#ITEMS[@]} 個 item)— 沒有建任何 issue" >&2; rm -f -- "${EPIC_BODY_FILE:-}"; exit 1; }
EPIC_URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create --repo "$GITHUB_REPO" \
  --title "$EPIC_TITLE" \
  --body-file "$EPIC_BODY_FILE" \
  ${EPIC_LABEL_ARGS[@]+"${EPIC_LABEL_ARGS[@]}"} --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"})
rm -f -- "$EPIC_BODY_FILE"
# 編號取自 create 印出的 issue URL。`… | basename` 拿不到:basename 不讀 stdin,EPIC_NUM 會是空字串,
# 之後每個 child 的 --parent 都落空(#356)。
EPIC_NUM=$(basename "$EPIC_URL")
case "$EPIC_NUM" in
  ''|*[!0-9]*)
    echo "✗ abort: 拿不到 epic issue 編號(create 輸出: '${EPIC_URL}')— 不建 children,免得 --parent 指向空值" >&2
    exit 1 ;;
esac

# 2. 建 N children,逐個 auto-apply --parent <epic> + (ordered 時)--blocked-by <prev>
PREV_CHILD=""
for ITEM in ${ITEMS[@]+"${ITEMS[@]}"}; do
  # ordered 模式:除第一個外,加 --blocked-by <prev>
  EXTRA_FLAGS=()
  if [[ "$BUNDLE_MODE" == "ordered" && -n "$PREV_CHILD" ]]; then
    EXTRA_FLAGS+=(--blocked-by "$PREV_CHILD")
  fi

  # 遞迴呼叫 idd-issue 邏輯(內部 reuse 3.A + 上面的 --parent / --blocked-by handler)
  # 每個 child 先以自己的 --blocked-by 重跑 Pre-flight 的 Gate 3(blocked-by-gate 那一段),再建 child、跑 handler
  CHILD_NUM=$(create_child_with_parent "$ITEM" "$EPIC_NUM" ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"})
  PREV_CHILD="$CHILD_NUM"
done
```

`unordered` 模式跳過 `--blocked-by` 套用,純 task list。`ordered` 模式形成嚴格鏈式(child[i] only blocked by child[i-1])。

**Epic 是 tracker（#357）**：它不被 diagnose、implement、verify，`/idd-all`（含 rest 模式）會跳過它，children 都結案後才結案；判定在 `scripts/tracker-check.py`（`epic` 或 `north-star` label，或正文的 `Phase: tracking`）。只要計數就用 milestone，要論述與排序才用 tracker：見 [`references/milestone-first-tracking.md`](../../references/milestone-first-tracking.md)。

##### Partial Failure(bundle 中途某 child 失敗)

| 失敗點 | 行為 |
|--------|------|
| 第一個 child 建立失敗 | abort 整個 invocation,清理已建的 epic(用 `gh issue close $EPIC_NUM --reason "not planned"`)。錯誤訊息名指失敗 child title |
| 第 N 個 child 失敗(N>1) | 不 abort;**continue** 後續 children;最後報告 partial success(N-1 成功 / total)。使用者可重跑 invocation 並用 `--parent <epic>` 補建漏掉的 |
| `--blocked-by` 中某 target GraphQL 失敗 | 該 target 的 Layer 1 失敗 → warning + 繼續嘗試下個 target;Layer 2 body blockquote 一律加(包括失敗 target);Layer 3 parent annotation 一律加 |
| Parent body PATCH 失敗 | child 仍建立成功;parent body 未更新 → warning + 退出非零 code,使用者可 `gh issue edit` 手動補 |

##### 與既有機制正交(不互相干擾)

| 機制 | 互動 |
|------|------|
| **Step 4.5 Auto-milestone** | 不論 bundle 是否 used,`--bundle-mode` 觸發時 epic + children 全部 assign 到該 milestone |
| **Step 4.7 Sister Sweep** | 對 bundle 的 epic parent 仍跑 sister sweep;sibling issues 不會被加進 epic 的 task list(它們是正交旁支) |
| **Group 模式** | 互斥(見 Pre-flight Gate 1) |
| **Step 0.5 / Step 2.5 Target Resolution** | 在 bundle flag handler 之前執行;`$GITHUB_REPO` 是 cross-repo refuse 的 source of truth |

#### 3.G — Group creation(multi-repo cross-linked,Phase 2B)

當解析結果是 group(從 `groups[]`、`--target group:<label>`、或 fork-aware Both 模式):

```
group = {
  primary:  {github_repo: "PsychQuant/foo"},
  tracking: [{github_repo: "PsychQuant/bar"}, {github_repo: "PsychQuant/glue"}],
  tracking_body_mode: "minimal" | "full"   # default "minimal"
}
```

**驗證**:`primary` 必須**剛好一個** repo。零個或多個 → refuse to create,報錯指出 group label。

**建立順序**:

```bash
# #439: 每個 repo 各查一次 label(「Label 規則」)。repo_labels <repo> 把該 repo 裡存在的 label 放進 LABEL_ARGS。
repo_labels() {
  LABEL_ARGS=()
  if LABELS=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-labels.py" resolve --repo "${1}" --type "$TYPE"); then :; else
    echo "⚠ labels could not be checked for ${1} (issue-labels.py exit $?) — creating the issue without labels" >&2; LABELS=""
  fi
  while IFS= read -r LABEL_LINE; do
    [ -z "$LABEL_LINE" ] || LABEL_ARGS+=(--label "$LABEL_LINE")
  done <<LABELS_EOF
$LABELS
LABELS_EOF
}

# 1. 在 primary repo 建 issue,用完整 body
repo_labels "$PRIMARY_REPO"
PRIMARY_URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create \
  --repo $PRIMARY_REPO \
  --title "$TITLE" \
  --body "$FULL_BODY" \
  ${LABEL_ARGS[@]+"${LABEL_ARGS[@]}"} --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}); PRIMARY_RC=$?
PRIMARY_URL="${PRIMARY_URL%$'\r'}"   # a CR from a CRLF-printing gh would make the number non-numeric
PRIMARY_NUM="${PRIMARY_URL##*/}"
case "$PRIMARY_NUM" in ''|0*|*[!0-9]*) PRIMARY_NUM="" ;; esac

# 1b. primary 沒建成就停（#438）。create 失敗時（label 不存在、gh-egress 拒絕 exit 10-15、網路）
#     PRIMARY_URL 是空的；繼續往下會在每個 tracking repo 建一張 body 是「Tracking primary: owner/repo#」
#     的 issue（別人 repo 上的懸空引用），再對 issue '' 留 cross-link comment。
if [ "$PRIMARY_RC" -ne 0 ] || [ -z "$PRIMARY_NUM" ]; then
  if [ -n "$PRIMARY_NUM" ]; then
    # an issue URL and a failure together: the issue may exist — a blind retry would file a duplicate
    echo "✗ group: gh-egress exited $PRIMARY_RC after printing $PRIMARY_URL — the primary issue may exist in $PRIMARY_REPO; check it before re-running" >&2
  else
    echo "✗ group: the primary issue was not created in $PRIMARY_REPO (gh-egress exit $PRIMARY_RC; its message is above)" >&2
  fi
  echo "  stopping: no tracking issue is created and no cross-link comment is posted" >&2
  exit 1
fi
NUMBER="$PRIMARY_NUM"; GITHUB_REPO="$PRIMARY_REPO"   # group mode 之後的步驟（Step 3.5 / 3.6 / 4）用 $NUMBER 與 $GITHUB_REPO 指 primary issue 與它的 repo（#645）

# 2. 在每個 tracking repo 建追蹤 issue
TRACKING_REFS=()
for TRACKING_REPO in ${TRACKING_REPOS[@]+"${TRACKING_REPOS[@]}"}; do
  if [ "$TRACKING_BODY_MODE" = "full" ]; then
    TRACKING_BODY="> Tracking primary: ${PRIMARY_REPO}#${PRIMARY_NUM}

${FULL_BODY}"
  else
    # minimal mode (default)
    TRACKING_BODY="> Tracking primary: ${PRIMARY_REPO}#${PRIMARY_NUM}
> ${ONE_LINE_SUMMARY}"
  fi

  repo_labels "$TRACKING_REPO"
  TRACKING_URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create \
    --repo $TRACKING_REPO \
    --title "$TITLE" \
    --body "$TRACKING_BODY" \
    ${LABEL_ARGS[@]+"${LABEL_ARGS[@]}"} --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"})
  TRACKING_NUM=$(basename "$TRACKING_URL")
  TRACKING_REFS+=("${TRACKING_REPO}#${TRACKING_NUM}")
done

# 3. 在 primary issue 留 comment,列出所有 tracking refs
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" comment $PRIMARY_NUM --repo $PRIMARY_REPO --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"} --body "$(cat <<EOF
Tracked in:
$(for ref in ${TRACKING_REFS[@]+"${TRACKING_REFS[@]}"}; do echo "- $ref"; done)
EOF
)"
```

**Primary 失敗處理**(#438):primary 沒建成（`gh-egress.sh create` 非 0 結束，或印出來的不是以 issue 號結尾的 URL）→ 整個 group flow 停在步驟 1b：不建任何 tracking issue、不留 cross-link comment，Step 5 回報失敗原因。Step 3.5 之後的步驟都需要一個真的 primary issue 號。

**部分失敗處理**:若 primary 建好但某個 tracking 失敗:
- **不**回滾已建的 issues(手動清理比較透明)
- 報告哪些成功、哪些失敗
- 使用者可以後續用 `--target <failed-repo>` 補建,然後手動加 cross-link

**Body mode 選擇**:
- `minimal`(預設):tracking issues 只放 `Tracking primary: X#N` + 一行摘要 → 適合單純記錄
- `full`:tracking issues 也放完整 body → 適合每個 repo 都需要獨立完整脈絡(例如不同團隊維護)

**回報格式**:
```
✓ Primary:    PsychQuant/foo#42  (https://github.com/PsychQuant/foo/issues/42)
✓ Tracking:   PsychQuant/bar#15  (https://github.com/PsychQuant/bar/issues/15)
✓ Tracking:   PsychQuant/glue#8  (https://github.com/PsychQuant/glue/issues/8)
✓ Cross-link comment added to PsychQuant/foo#42
```

### Step 3.5: Discussion Metadata Helper（討論型 issue，v2.93.0+，#141 + #142）

**目的**：討論型 issue（advisor briefing / review-feedback / 等決定 / 等 collaborator 回應）建完後，現行 skill 不 surface GitHub right-sidebar metadata（assignee / label / milestone）。本 step 在 issue 已建立（有 `$NUMBER`）之後、Step 4 附件上傳之前，**advisory** 地把這些 metadata surface 出來。

> **Lean-v1 scope（#141 完整 spec 的精簡本質）**：detection 只收 `--discussion` flag（+ 一個 config opt-in 的 body heuristic）；metadata 只做 assignee / label / milestone 三項 advisory；**Native relationship suggestion (deferred — 見下方 (d))**。這是刻意的最小切面，不是遺漏。

#### Detection：何時啟動本 helper

Lean-v1 **只有兩個** trigger（design Q1 自身建議的預設）：

1. **Primary — explicit flag**：invocation 帶 `--discussion`（或 `--type discussion`）。
2. **Opt-in fallback — body heuristic**：**預設 off**，只有 config `.claude/issue-driven-dev.local.json` 設 `"discussion_metadata_heuristic": true` 時，才對 body 掃 plain-language signal（`cc @<login>` + 「briefing / summary / 等決定 / review feedback」+ ≥3 個 `#N` reference）。關掉時，標準 bug/feature issue **絕不**被這 4-prompt ceremony 打擾。

命中任一 → 在 bootstrap list 補一個 **conditional** stage task（只有命中才建；標準 case 不建）：

```text
TaskCreate(name="discussion_metadata_helper",
           description="Step 3.5 (#141): detection 命中 → advisory assignee / label / milestone。surface-only，unattended 絕不 auto-set outward-facing metadata。")
```

#### Interaction 模式（surface-only 契約，CRITICAL）

- **attended**：以下每個 sub-step 用 `AskUserQuestion`（Claude runtime tool，非 shell）問使用者，選 Yes 才實際 `gh issue edit`。
- **repo 一律用 `$GITHUB_REPO`（`owner/repo`）**，不用 `$REPO`：Step 2.6 的 `$REPO` 是去掉 owner 的 repo 名稱，而且只在 body 有 mention 時才會設。把它當 `--repo` 或放進 `repos/…` 路徑，gh 會拒絕（要 `OWNER/REPO` 格式）或 404；沒設時 `--repo ""` 會落到 cwd 的 repo，cross-target 時就是改錯 repo（#440）。(b) label 那一段也用 `$GITHUB_REPO`（#411）。
- **assignee / milestone 的 edit 走 `scripts/gh-egress.sh edit`**（metadata-only、沒有 drafted body，仍過同一道 gate —— 與 Step 4.5 的 milestone 指派一致，#202）。
- **unattended**（`/idd-all #N --pr` 等）：`AskUserQuestion` 被抑制 → **不呼叫任何 `gh issue edit --add-assignee/--add-label/--milestone`**，改成在 Step 5 report 印一段「建議的 metadata（未套用）」讓人事後手動決定。**outward-facing metadata 在 unattended 下絕不 auto-set**（#141 Key Decision）。

#### (a) Assignee suggestion

候選 **只來自 body 內已通過 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md) 5-step protocol 的 `@login`**（Step 2.6 已驗證的 set）—— 不重新猜、不從 memory 撈。

```text
AskUserQuestion:
  "偵測到討論型 issue，body 內驗證過的 recipient：@<login>。設為 assignee？"
  options:
    - "Yes, assign @<login>"          → bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$NUMBER" --repo "$GITHUB_REPO" --add-assignee "<login>" --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}
    - "Pick different assignee"        → 二層：列 collaborators（gh api repos/$GITHUB_REPO/collaborators）
    - "Skip — 不設 assignee"
```

#### (b) Label suggestion（#142 Safeguard 1 + 2 baked in）

label 名稱 **config-overridable**：讀 `discussion_label`（`.claude/issue-driven-dev.local.json`，物件形 `{name,color,description}` 或純字串；預設 `discussion` / `0E8A16` / "Open question awaiting decision or input"）。

```
AskUserQuestion:
  "加上 `$LABEL_NAME` label？（區分於 implementation issue）"
  options:
    - "Yes, add（label 已存在）"
    - "Yes + auto-create if missing"
    - "Skip"
```

**#142 Safeguard 2 — Pre-add existence check**（`--add-label` 路徑，label 已存在的假設要先驗）。`gh issue edit --add-label X` 對不存在的 label 行為 inconsistent（有時 error、有時 server-side 用 default 白色 silently auto-create），故 add 前先讀：

```bash
label_exists() { # ${1}=name → 0 exists · 1 missing · 2 lookup failed — exact REST lookup (#411)
  # The lookup itself is scripts/issue-labels.py (#439), the one place that asks whether a label exists:
  # `GET repos/<repo>/labels/<name>`, not `gh label list --search` (a best-match search capped at 30 results,
  # GraphQL, and `grep -qx` read the name as a pattern). GitHub matches label names ignoring case. A name that is
  # `.`/`..`, or has such a part or an empty part between slashes, is never looked up: `labels/.` is the list endpoint.
  python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-labels.py" exists --repo "$GITHUB_REPO" -- "${1}"
}
# 這一段給 create 之後才加的 label（discussion / custom）。Type 的 label 在 create 之前就查過了（Step 3「Label 規則」，#439）：
# GitHub 的預設 label 只有 bug / enhancement / documentation 等九個，feature / refactor / docs / meeting 都不在裡面。
if label_exists "$LABEL_NAME"; then
  gh issue edit "$NUMBER" --repo "$GITHUB_REPO" --add-label "$LABEL_NAME"   # verified-exist → 安全 add
else
  echo "⚠ Label '$LABEL_NAME' 不存在於 $GITHUB_REPO（或查詢失敗，訊息見上）— 不 blind add（--add-label 對不存在 label 行為 inconsistent，"
  echo "  有時 server-side 用 default 白色 silently auto-create，正是 #142 S2 要防的 edge case）。"
  echo "  → 回上面 AskUserQuestion：option 2（auto-create，走下方 Safeguard 1 的 verify-by-read）或 option 3（skip）。"
  # 兩條路都不落到未驗證的 blind add：auto-create 建好 + verify 後才 add；skip 則不 add。
fi
```

**#142 Safeguard 1 — VERIFY by reading back**（auto-create 路徑）。`gh label create` 成功時**無 stdout**，且對「已存在」case 也 silently noop —— exit code + stdout 無法區分「剛建成」「早就有」「靜默失敗」。唯一可靠偵測是建完再讀回。名稱、說明與顏色由區塊自己從設定讀。`<CWD>` 是路徑：值裡的單引號寫成 `'\''`（[`self-contained-blocks.md`](../../references/self-contained-blocks.md)）：

```bash
GITHUB_REPO='<OWNER/REPO>'; CWD='<CWD>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" repo="$GITHUB_REPO" dir="$CWD" || exit 1
# The fields are read from the configuration here: free text is not typed into a shell line (#414).
# find-idd-config.sh: 1 = there is no configuration, and the defaults hold; above that it could not tell.
CONFIG_PATH=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/find-idd-config.sh" path --cwd "$CWD"); CONFIG_RC=$?
[ "$CONFIG_RC" -le 1 ] || { echo "✗ the configuration could not be read: no label was made" >&2; exit 1; }
LABEL=$(if [ "$CONFIG_RC" -eq 0 ]; then cat "$CONFIG_PATH"; else echo '{}'; fi | jq -ce '
  {name: "discussion", color: "0E8A16", description: "Open question awaiting decision or input"}
  + (.discussion_label // {} | if type == "string" then {name: .} else . end)
  | if [.name, .color, .description] | all(type == "string" and . != "" and (test("[[:cntrl:]]") | not)) then . else error("discussion_label has a field that is empty, no text, or has a control character in it") end') \
  || { echo "✗ discussion_label could not be read from the configuration (the message above says why): no label was made" >&2; exit 1; }
LABEL_NAME=$(printf '%s' "$LABEL" | jq -r .name); LABEL_DESC=$(printf '%s' "$LABEL" | jq -r .description); LABEL_COLOR=$(printf '%s' "$LABEL" | jq -r .color)
gh label create "$LABEL_NAME" --repo "$GITHUB_REPO" \
  --description "$LABEL_DESC" --color "$LABEL_COLOR" 2>/dev/null
# the lookup that label_exists() of the Safeguard 2 block makes: a function does not last into another block (#414)
if python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-labels.py" exists --repo "$GITHUB_REPO" -- "$LABEL_NAME"; then
  printf "✓ Label '%s' verified in %s\n" "$LABEL_NAME" "$GITHUB_REPO"
  printf 'LABEL_NAME=%s\n' "$LABEL_NAME"   # 給加 label 的那一段用；zsh 的 echo 會展開名稱裡的 \n
  echo "FRESH_LABEL_CREATED=1"   # 給 Step 5 Safeguard 3 hint 用（只在真的新建時提示）
else
  echo "✗ ABORT: gh label create 之後讀不回 label（不存在，或讀取失敗、訊息見上）— 查 API quota / 權限 / 網路後重跑"
  exit 1
fi
```

> GitHub label API 是 strongly consistent（建完立即可讀），**first read 即可**，不需 retry backoff（#142 Q1）。cache lag 只發生在 web UI autocomplete，見 Step 5 Safeguard 3。

#### (c) Milestone suggestion（只在偵測到 time-bound signal）

僅當 body 含 **time-bound** deadline reference（「next meeting」「下次 advisor meeting」「下週」「month-end」等）才問；否則整段 skip（討論 issue 多數不綁時間）。沒有寫入權時也整段 skip（`target-place.py access` 不是 `write`，#363）。命中時 reuse 既有 **Step 4.5 auto-milestone machinery**（`gh api repos/$GITHUB_REPO/milestones` 建 / 列、`gh-egress.sh edit "$NUMBER" --repo "$GITHUB_REPO" --milestone …` 指派），不重造：

```
AskUserQuestion:
  "偵測到 time-bound 討論（提及 'next advisor meeting'）。掛 milestone？"
  options:
    - "Pick existing milestone"   → 列 open milestones
    - "Create new milestone"      → 二層問 title（+ 選填 due date，空=open-ended，#141 Q3）
    - "Skip"
```

#### (d) Native relationship suggestion (deferred — lean-v1 不實作，disclosed)

- [~] **Native relationship suggestion (deferred)** — body 內 `#N` 用 GitHub 2024+ GraphQL（`addBlockedBy` 等）建 structured relationship，比 body text reference 多 sidebar backlink。**本 cluster 刻意不做**，理由：(1) 複雜度/風險最高（需 relationship-type picker UI）；(2) #141 spec 自身將其框為「reuse v2.52.0+ `--blocked-by` code path」的後續工作，而該 path 尚未一般化成可獨立呼叫的 primitive；(3) design Q4 裁定 body text reference 本來就保留（與 native backlink 互補不重複），所以延後不損失現有 inline context。點亮條件：`--blocked-by` 的 GraphQL mutation 抽成可重用 helper 後，再接本 (d)。

### Step 3.6: Baseline auto-tag（rollback anchor，v2.94.0+，#85）

Issue 建立成功、拿到 Step 3.A 驗證過的 `$NUMBER` 之後，`tag_baseline` step 在 **issue 所在的 repo**（`$GITHUB_REPO`）打一個 **rollback baseline** tag，標記「issue 開案當下**遠端**預設分支所指的 commit」（#628：不是本機的 HEAD），方便日後一秒切回開工前的乾淨狀態（`git checkout idd-{N}-baseline`），不用記 commit hash。

`$NUMBER` 是哪一張 issue，依 Step 3 的建立模式而定（#438）：

| 模式 | `$NUMBER` |
|------|-----------|
| Single repo（3.A） | 剛建好的那張 issue |
| Group（3.G） | **primary** issue —— 3.G 在 primary 建成後設 `NUMBER="$PRIMARY_NUM"` 與 `GITHUB_REPO="$PRIMARY_REPO"`，所以 tag 打在 primary 的 repo（#645）。tracking issue 只是指向 primary 的指標，不另外打 tag |
| Bundle（3.B） | 編號擷取的問題另由 #356 追蹤，本表不定義 |

Group mode 的 primary 沒建成時 3.G 已經停下，不會走到這一步。

**tag 打在哪裡（#645）** — `--target` 或 group 會讓 issue 所在的 repo 與目前所在的 clone 不是同一個。`scripts/baseline-tag.py place` 回答是哪一種。只有這兩種，不得依性質相似類推第三種：

| `place` 的回答 | 條件 | 做法 |
|------|------|------|
| `cwd` | 目前的目錄在 git work tree 裡，而且 remote `origin` 寫的 URL 指向 `$GITHUB_REPO`（不分大小寫、有沒有 `.git` 都算） | 照下面的 git 流程：fetch、`git tag`、`git push "$PUSH_REMOTE"` |
| `api` | 其餘全部：目錄不在 git work tree 裡、沒有 `origin` 或它沒有 URL、URL 不是 GitHub repo 的寫法、URL 指向別的 repo 或別的 host | 不在這個目錄建 tag，也不 push。`scripts/baseline-tag.py remote` 用 REST API 在 `$GITHUB_REPO` 遠端預設 branch 目前指向的 commit 上建立 tag |

`api` 這一種不看目前 clone 裡有沒有同名的 tag：那是另一個 repo 的 tag。tag 已經在 `$GITHUB_REPO` 上時照樣略過（idempotent）。`place` 沒有回答（script 跑不起來）時不打 tag、印警告，不退回在目前的目錄打。

**Config gate（預設 on，可 opt-out）** — 讀 walked-up config 的 `auto_tag`（schema 見 [`references/config-protocol.md`](../../references/config-protocol.md#auto_tag-field)）：

```bash
AUTO_TAG_ENABLED=$(jq -r '.auto_tag.enabled // true' "$CONFIG_PATH" 2>/dev/null || echo true)
[ "$AUTO_TAG_ENABLED" = "false" ] && { echo "→ auto_tag disabled — skipping baseline tag"; }   # opt-out: skip entirely
```

啟用時：

```bash
BASELINE_FMT=$(jq -r '.auto_tag.baseline_format // "idd-{N}-baseline"' "$CONFIG_PATH" 2>/dev/null || echo "idd-{N}-baseline")
PUSH_REMOTE=$(jq -r '.auto_tag.push_remote // "origin"' "$CONFIG_PATH" 2>/dev/null || echo origin)
TAG="${BASELINE_FMT/\{N\}/${NUMBER:-}}"                   # idd-{N}-baseline → idd-42-baseline (guarded below)
# #412: tag only a real issue number. An empty or non-numeric $NUMBER (the issue was not created, or a mode
# that keeps its number in another variable) would tag `idd--baseline`, and the idempotent check below would
# then hide every later failure as "already exists". Checked before anything is asked of GitHub.
case "${NUMBER:-}" in ''|0*|*[!0-9]*) BASELINE_SKIP="no valid issue number ('${NUMBER:-}')" ;; *) BASELINE_SKIP="" ;; esac
# #645: the tag belongs to the repository of the issue. `place` prints `cwd` only when this directory is a clone
# whose origin is $GITHUB_REPO; `api` in every other case. No answer (the script could not run) → no tag at all.
BASELINE_PLACE=""
[ -n "$BASELINE_SKIP" ] || BASELINE_PLACE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/baseline-tag.py" place --repo "$GITHUB_REPO") || BASELINE_PLACE=""
[ "$BASELINE_PLACE" != cwd ] || DEFAULT_BRANCH=$(gh api "repos/$GITHUB_REPO" --jq .default_branch)   # REST: a cloud session has no GraphQL (#806)

if [ -n "$BASELINE_SKIP" ]; then
    echo "⚠ auto_tag baseline: $BASELINE_SKIP — graceful-skip, not tagging"
elif [ "$BASELINE_PLACE" = api ]; then
    # Another repository than this clone's (or no clone here): no `git tag`, no `git push`, and the tags of this
    # directory are not looked at. The script prints what it did; its failure is a warning, never an abort.
    if python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/baseline-tag.py" remote --repo "$GITHUB_REPO" --tag "$TAG" 2>&1; then :; else
        echo "⚠ auto_tag baseline: could not tag $TAG in $GITHUB_REPO through the API — no baseline tag (graceful-skip, continuing)"
    fi
elif [ "$BASELINE_PLACE" != cwd ]; then
    echo "⚠ auto_tag baseline: could not tell whether this directory is a clone of $GITHUB_REPO — no baseline tag (graceful-skip, continuing)"
# idempotent: a tag that already exists is skipped (re-running idd-issue never re-tags)
elif git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
    echo "→ $TAG already exists — skip (idempotent)"
else
    # #628: baseline = the commit the REMOTE default branch points to now, read by a fetch.
    # A tag on the local branch would make `git push <remote> <tag>` upload every local commit the remote
    # does not have yet: opening an issue would publish work nobody chose to push.
    REMOTE_REF="refs/remotes/$PUSH_REMOTE/$DEFAULT_BRANCH"
    if [ -n "$DEFAULT_BRANCH" ] \
       && git fetch -q "$PUSH_REMOTE" "+refs/heads/$DEFAULT_BRANCH:$REMOTE_REF" 2>/dev/null \
       && BASE_SHA=$(git rev-parse -q --verify "$REMOTE_REF^{commit}"); then
        if git tag "$TAG" "$BASE_SHA" && git push "$PUSH_REMOTE" "$TAG"; then
            echo "→ tagged $TAG at $PUSH_REMOTE/$DEFAULT_BRANCH ($BASE_SHA) + pushed to $PUSH_REMOTE"
            # Say so when the local branch has commits the baseline does not include.
            AHEAD=$(git rev-list --count "$BASE_SHA..refs/heads/$DEFAULT_BRANCH" 2>/dev/null || echo "")
            case "$AHEAD" in
                ''|0) ;;
                *) echo "  ℹ local $DEFAULT_BRANCH is $AHEAD commit(s) ahead of $PUSH_REMOTE/$DEFAULT_BRANCH: the baseline does not include them, and they were not pushed" ;;
            esac
        else
            echo "⚠ auto_tag baseline: git tag/push failed (fork / no push permission / rejected) — graceful-skip, continuing"
        fi
    else
        echo "⚠ auto_tag baseline: could not read $PUSH_REMOTE/$DEFAULT_BRANCH from the remote — no tag (graceful-skip, continuing)"
    fi
fi
```

**為什麼打在遠端的 commit，不打在本機 HEAD（#628）**：`git push <remote> <tag>` 會把 tag 指向的 commit 和它所有的祖先一起上傳。本機預設分支領先遠端時（有還沒推送的 commit），把 tag 打在本機 HEAD 再推，等於開一張 issue 就把那些 commit 公開。所以先 fetch，tag 打在 `refs/remotes/<push_remote>/<default>`：推送這個 tag 不會帶上任何遠端還沒有的 commit。這也是 skill-best-practices Practice 8 把 baseline tag 列為「做完回報、不必先問」的前提。本機領先時，輸出會多一行說明 baseline 不含本機多出來的 commit；fetch 失敗（離線、remote 沒有這個分支）就不打 tag，不退回本機 HEAD。

**鐵律 — graceful-skip，never abort**：tag 或 push 失敗（fork 無 push 權限、remote reject、default-branch 解析失敗等）**只 warn，絕不 abort** `idd-issue`（per IDD warn-continue pattern）。tag 是便利 checkpoint，不是 issue 建立的成敗條件。tag 打在 issue 所在的 repo（上表，#645）：`cwd` 那一種 push 到 `push_remote`（預設 `origin`），`api` 那一種不 push。沒有打成 baseline tag 時（輸出有 `⚠ auto_tag baseline:` 開頭的行），Step 5 的報告寫明沒有打 baseline tag 與原因。intermediate step（diagnose / plan / implement）不 tag；phase-level tag 留手動。

### Step 4: 附加所有原始素材（鐵律：預設全保留）

> 引用 Step 1 的「資料保留鐵律」：來源中**任何附件都要全部交給這一步**，不論張數、不論格式。
> 不問「要不要附」。設定 `attachments_mode` 是 `local`、或使用者帶了 `--no-upload` 時（同一份規則的〈只存本機的附件〉，#420）什麼都不問，檔案留在本機。其他時候只有三件事要問，合成一題：公開 repo 上要不要上傳、別人帳號底下的 repo 上要不要建立 release、不知道 target repo 的 `attachments_mode` 時要不要上傳（`mode-unknown`，#420）。照 [`rules/process-attachments.md`](../../rules/process-attachments.md)〈公開 repo：先不上傳，問一次〉與下一節。

**沒有附件就跳過這一步**（不呼叫 script，也不建立 release）。有附件時，每個附件一組 `--file <路徑> --desc <簡短描述>`。互動時先把下面這一行加上 `--check` 跑一次，印出 `plan<TAB>ask<TAB>…` 就照上面那一節問一次；無人值守時不問，直接跑：

```bash
# $SCRUB_LEVEL 是 Step 0.6 解析出來的值。變數不跨 Bash 呼叫：這裡是空的時候 script 當成 enforce（不上傳）。
# $EMAIL_ATTESTED 是使用者確認過可以貼出的 email 地址與家目錄路徑（建 issue 時帶過 --email-attested 的那一份），沒有就不帶。
# PUBLIC_POLICY=upload 只在使用者明說要上傳到這個 repo 時設（公開，或 --check 答 mode-unknown），CREATE_RELEASE=yes 只在使用者同意建立 release 時設。
CWD='<CWD>'   # --cwd 給的路徑，沒有帶就是 session 所在的資料夾：設定 attachments_mode 從這裡讀，只存本機的檔案放這裡（#420）
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" dir="$CWD" || exit 1
# --no-upload：使用者這次帶了 --no-upload 就填 yes，否則 no。沒填好 script 會停下，不上傳
IDD_CALLER=idd-issue python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/attach-upload.py" --no-upload '<yes|no>' --cwd "$CWD" \
  --repo "$GITHUB_REPO" --issue "$NUMBER" --scrub-level "$SCRUB_LEVEL" --public-policy "${PUBLIC_POLICY:-skip}" \
  --create-release "${CREATE_RELEASE:-own}" --release "${ATTACHMENTS_RELEASE:-attachments}" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"} \
  ${EMAIL_ATTESTED:+--email-attested="$EMAIL_ATTESTED"} \
  --file "/tmp/idd-issue-attachments/issue_pending_AbC123.png" --desc "snq_timeline" \
  --file "/tmp/idd-issue-attachments/proposal.pdf" --desc "snq_example_113A272"
```

`scripts/attach-upload.py` 的結果只有下面四種（封閉列舉，檔頭有完整說明）：

| 情況 | script 做的事 | stdout（一個檔一行） | 你接著做 |
|---|---|---|---|
| 沒有 `--file` | 不呼叫 gh | （無） | 無 |
| 下面兩列都不成立 | release 不存在就建立；每個檔以 ASCII 檔名上傳，撞名就換名、不覆蓋（#286） | `uploaded<TAB>檔名<TAB>URL` | 用 `gh-egress.sh edit` 把每個 URL 寫進 issue body：圖片（`.png`/`.jpg`/`.gif`）寫 `![desc](url)`，其他寫 `[desc](url)`。正文有先前留下的「未上傳」清單時，同一次刪掉那兩個 `idd:attachments-not-uploaded` 標記與中間那一段 |
| 設定 `attachments_mode` 是 `local`，或 `--no-upload yes`（#420） | 不建立 release、不上傳；檔案複製到 `.claude/.idd/attachments/issue-N/`（git 忽略，只追蹤 `_manifest.json`），經 `gh-egress.sh` 在 issue body 加 `### Local attachments（僅存本機的附件）` 表格（檔名、相對路徑、SHA-256） | `local<TAB>檔名<TAB>路徑<TAB>bytes<TAB>SHA-256` | Step 5 的報告寫明哪些附件只存在這台機器、別人讀不到、git 不會備份，請使用者把 `.gitignore`（有改動時）與 manifest commit；stderr 有 `⚠`（雲端 session）就轉告要另外存檔 |
| 沒有寫入權（`enforce`、空的、不認得的值）；在雲端 session（#958，不論旗標怎麼帶）；不上傳而執行目錄不屬於 issue 所在的 repo（#420）；不知道 issue 所在 repo 的 `attachments_mode`（執行目錄不是它的 clone，設定也沒有提到它，#420）或公開 repo，而使用者沒有說要上傳；或 owner 不是執行者的帳號、沒有 release 而使用者沒有同意建立 | 不建立 release、不上傳；經 `gh-egress.sh` 在 issue body 加一段「未上傳」清單（檔名、大小、SHA-256，不含本機路徑）；stderr 一行說明原因與檔案在本機的位置 | `not-uploaded<TAB>檔名<TAB>bytes<TAB>SHA-256` | Step 5 的報告寫明哪些附件沒有上傳、原因，以及 stderr 列的本機位置 |

exit 0 是上面四種之一；exit 1 是上傳或複製失敗，或「未上傳」清單寫不進 issue body（這時 issue 上沒有任何附件的紀錄，照實回報；雲端 session 照下一段）；exit 2 是呼叫方式錯了、設定讀不出來、`attachments_mode` 不是 `release` 或 `local`、或這個設定寫在沒有人讀的地方（鍵拼錯、寫在順位較低的設定檔），什麼都沒做：把 stderr 轉給使用者，不要拿掉旗標重跑。

雲端 session 裡，寫進 issue body 的整份文字可能要先給人看（#778）。這時是 exit 1、沒有寫入，stderr 寫出那份全文留在哪個檔。同時印了 `--shown` 的摘要值、而且有人在場時：把那個檔**完整**給人看，他同意後同一個呼叫加上 `--shown '<印出的值>'` 再跑一次；值照抄，不要自己算。沒有人在場、或沒有印摘要值（`security` hold、credential、檢查跑不起來）時不寫：把那個檔裡的清單（檔名、大小、SHA-256）放進 Step 5 的報告。

#### 命名規則

`issue_${NUMBER}_${DESC}.${EXT}` — `DESC`（`--desc`）用 snake_case 簡短描述附件內容，**只用 ASCII**：GitHub 會把 asset 檔名裡的非 ASCII 字元剝掉，script 先把它們摺成底線，整段被摺光就改用序號（#286）。範例：

- `issue_5_snq_timeline.png` — SNQ 申請時程圖
- `issue_5_snq_criteria.png` — SNQ 評分標準
- `issue_5_snq_example_113A272.pdf` — 同類前例計畫書
- `issue_4_telegram_msg_8169455616_photo1.jpg` — Telegram 原圖

#### 違規情境（檢查清單）

跑完 Step 4 後**必須**確認以下都成立，否則回頭補：

- [ ] Step 1 列出的每個附件都有一行 stdout（`uploaded`、`local` 或 `not-uploaded`），行數 = 附件總數
- [ ] 每個 `uploaded` 的 URL 都已寫入 issue body（`![]()` 或 `[]()`）；`local` 與 `not-uploaded` 的由 script 寫進 body，不必再寫
- [ ] 沒有以「使用者沒明說要附」為由跳過任何素材
- [ ] Telegram 附件先用 `download_message_media` 下載；呼叫失敗時有走 fallback 提示（含失敗原因），不是靜默略過

> **Private repo 圖片渲染**：Release asset URL 在 issue/comment 的 markdown 中可以正常渲染，前提是查看者是 repo 的 collaborator 且已登入 GitHub。不需要把 repo 改成 public。

### Step 4.5: 自動建立 Milestone（來源為文件時）

當來源是一整個文件（.docx 等），所有 issues 建完後自動建立 milestone 並指派：

```bash
# #363: a milestone is made only in a repository the user can write to.
MS_ACCESS=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" access --repo "$GITHUB_REPO") || MS_ACCESS=third-party
[ "$MS_ACCESS" = write ] || { echo "→ Step 4.5 skipped: 對 $GITHUB_REPO 沒有寫入權，不建 milestone"; exit 0; }
# 從檔案名稱或文件標題推導 milestone 名稱
# 例：「網站調整內容.docx」→ milestone 名稱問使用者，預設用文件標題

# 建立 milestone
gh api repos/$GITHUB_REPO/milestones \
  -f title="$MILESTONE_NAME" \
  -f description="來源：$SOURCE_FILE — $ISSUE_COUNT 個 issues (#first-#last)" \
  -f state="open"

# 所有剛建立的 issues 都指派到此 milestone
for n in $(printf '%s' "$ALL_ISSUE_NUMBERS"); do
  # metadata-only edit (no drafted body) — still routes through the gate for uniform egress (#202)
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit $n --repo $GITHUB_REPO --milestone "$MILESTONE_NAME" --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}
done
```

**觸發條件**：來源為文件（.docx, .pdf, .md 等）且建立了 2 個以上 issues。
**命名**：優先用文件內的主標題，沒有則問使用者。
**不觸發**：單一 issue 或非文件來源。

### Step 4.6: Clarity Surface (v2.71.0+, PsychQuant/issue-driven-development#135)

**Compliance**: this step implements the **Terminology / Semantic accuracy** axis(third axis in IDD quality framework — alongside IC_R010 Confidence + IC_R007 Verbatim)per the composable primitive pattern in `/idd-clarify` skill。

**Why this step**:當 issue 來源含 domain-specific terms(統計 / ML / 商業分析 / medical / legal),source 用詞可能跟 canonical term 有 mismatch(QEF #804「特徵值」實際是「分群變數」typical case)。或 source 描述 analysis 需要 X 但未指明 X 來源(missing-context gap)。Without this step,downstream `idd-diagnose` / `idd-implement` chain 繼承錯誤越走越歪。

**Rule (SHALL, mandatory)**:在 Step 4.5 milestone 完成後、Step 4.7 sister sweep 開始前,**必須** auto-delegate `/idd-clarify $NEW_ISSUE_NUMBER`,除非 `--multi-finding` mode。

**Trigger predicate**:

| Source type | Step 4.6 行為 |
|---|---|
| `.docx` / `.pdf` doc source | auto-delegate `/idd-clarify` |
| Pasted text(含 mixed text+pasted images)| auto-delegate `/idd-clarify` |
| Telegram chat / Apple Mail / Apple Notes | auto-delegate `/idd-clarify` |
| `--multi-finding` mode | **SKIP**(per design D3 — 每 finding sub-invocation 跑會 multiply prompt) |

**multi-finding 裡還沒回答的問題怎麼記（#837）**：這個 mode 不跑 `/idd-clarify`，草擬正文時手上有使用者還沒回答的問題，就在那張 issue 的正文末段照 [`/idd-clarify` Step 5a](../idd-clarify/SKILL.md) 的格式寫 `### Clarity Surface` 區塊：表頭照抄、一列一個問句，Status 只寫 `surfaced`。`open`、`pending` 這類其他的值，`/idd-diagnose` Step 0.5 會擋下。沒有這種問題就不寫這個區塊。

**Procedure**:

```text
# Skip in --multi-finding mode
if [ -n "$MULTI_FINDING_MODE" ]; then
  echo "→ Step 4.6 skipped: --multi-finding mode (per #135 v4 design D3)"
else
  # Delegate to idd-clarify; capture exit code
  Skill(skill="issue-driven-dev:idd-clarify", args="#$NEW_ISSUE_NUMBER --repo $GITHUB_REPO")
  CLARIFY_EXIT=$?

  if [ $CLARIFY_EXIT -ne 0 ]; then
    # Failure handling: emit deferred placeholder so downstream gate doesn't silently bypass
    DEFERRED_BLOCK="

### Clarity Surface (deferred — see retry hint)

| Type | Source | Question for you | Status |
|---|---|---|---|
| (deferred) | /idd-clarify invocation failed | Run /idd-clarify #$NEW_ISSUE_NUMBER manually to populate | deferred |
"
    # #363: no placeholder in an issue the user cannot write to.
    C46_ACCESS=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" access --repo "$GITHUB_REPO") || C46_ACCESS=third-party
    # 讀不到正文就不寫（#833）：只剩 placeholder 的 NEW_BODY 會把剛建立的 issue 蓋掉。
    if [ "$C46_ACCESS" != write ]; then
      echo "⚠ /idd-clarify failed (exit $CLARIFY_EXIT)；對 $GITHUB_REPO 沒有寫入權，正文不加 placeholder — say so in the Step 5 report; continuing to Step 4.7" >&2
    elif CURRENT_BODY=$(gh issue view "$NEW_ISSUE_NUMBER" --repo "$GITHUB_REPO" --json body --jq '.body') \
       && bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$NEW_ISSUE_NUMBER" --repo "$GITHUB_REPO" --body "${CURRENT_BODY}${DEFERRED_BLOCK}" --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}; then
      echo "⚠ /idd-clarify failed (exit $CLARIFY_EXIT) — appended deferred placeholder; continuing to Step 4.7" >&2
    else
      echo "⚠ /idd-clarify failed (exit $CLARIFY_EXIT) and the placeholder was not written: the body of #$NEW_ISSUE_NUMBER was not read or the write was refused (see above) — say so in the Step 5 report; continuing to Step 4.7" >&2
    fi
  fi
fi
```

**無人值守時把訊號傳下去（#422）**：呼叫者帶了 `UNATTENDED MODE` directive 時，上面那個 `Skill` 呼叫的 args 末尾照樣附上那一行。這裡只傳 `--repo`，`/idd-clarify` 不知道 run 的資料夾，少了這一行會去問不在場的人。

**有人在場時當場問（#422）**：委派的 `/idd-clarify` 跑到它的 Step 6.5 才算完成：issue 已經建立，這時用選項框問剛掃出的列，每列一題、每輪最多 4 題、每題都有「稍後」（[`references/clarity-questions.md`](../../references/clarity-questions.md)）。問題問完才接 Step 4.7。選「稍後」、沒有人回答或沒有問成都不是失敗，不加 placeholder：那幾列維持 `surfaced`，Step 5 的報告列出它們，`/idd-diagnose` 會再問一次。無人值守時不問，和原本一樣。

**沒有寫入權（#363）**：結果只顯示在終端機，不寫進正文、不存檔，失敗時也不加 placeholder；Step 5 的報告列出那些列。

**Why deferred placeholder on failure**:Step 0.5 gate(in `idd-diagnose`)greps for `### Clarity Surface` block。若 Step 4.6 failure silent skip,downstream gate 看 body 缺 block,fall through to「legacy issue」branch(per `idd-diagnose-clarity-gate` backward-compat scenario)→ silently bypass。Deferred placeholder 強制 user explicit attention,符合「surface 不 silent ignore」哲學。

**Ordering invariant**:

```
Step 4.5 Milestone  →  Step 4.6 Clarity Surface  →  Step 4.7 Sister Sweep  →  Step 4.8 Split Umbrella SOP
```

Step 4.7 sister sweep 讀 body **AFTER** Step 4.6 已 append annotation,所以 sister sweep 看到的 body 是 已加 Clarity Surface 後的版本。Anti-order(clarity 在 sister 之後)會讓 sister scan 看到 source 原詞 surface 出 sister concern,實際只是 terminology problem 該由 clarify 處理 — 兩個 axis 混淆,per design D1 rationale。

**Why mandatory not advisory**:per design D2 + #135 v4 — clarity 是 first-class quality axis,不該被 silent skip。`--multi-finding` 的 skip 是 narrow exemption(cost prevention),不是 escape hatch。

**Backward compat for unattended mode**:`/idd-all` UNATTENDED MODE directive 下 Step 4.6 仍 auto-delegate。`/idd-clarify` 自己處理 unattended decision(per sister #137 contract,deferred — 暫定 fail-fast)。

### Step 4.7: Linked-Context Sister Sweep

**Per IC_R011 follow-up filing checkpoint** (see [`references/ic-r011-checkpoint.md`](../../references/ic-r011-checkpoint.md))。

**Trigger condition**: 在 Step 5 (回報並停止) 前,scan 3 個 linked-context 來源 sibling-concern markers(per canonical §2 heuristic):
- **Issue body draft** — `also` / `additionally` / `related` / 「另外」 / 「順便」 / `BTW` 等 sister marker 暗示超出 primary scope 的旁支
- **Linked attachments** (per IC_R007 attachments policy) — 附件內部 reference 沒被帶進 body 的 sibling concern
- **Recent session conversation** — invocation 前 ~20 turn 的 orphan 提及(bug / refactor / observation 沒被捕捉)

Empty surface list = legitimate silent no-op(per canonical §4 `(none surfaced)`)。

**Per-step deviation**:
- **Light-touch surfacing** — per canonical §6, `/idd-issue` is light-touch (filing-active moment, double-prompt risk)。Heuristic 須**明顯命中** linked context 才 surface;乾淨的 single-issue invocation(無附件、無 scout history)預期 empty,直接跳過 audit trail 的 `(none surfaced)` 也可。
- **Parent direction** — Sibling issues reference the just-created `#NEW_ISSUE` as parent context, **NOT** vice versa。Just-created issue body stays focused on user's primary concern;sibling issue 的 title 用 `(sibling concern from #$NEW_ISSUE)` suffix,body 含 canonical §7 footer。
- **Audit trail target**:`### Linked-Context Siblings Filed` (since v2.48.0; the heading itself carries no version or issue number, canonical §4.1) PATCHed into the just-created issue body(per canonical §4.1 heading conventions table)。 `(category: audit-block-append, scope: "### Linked-Context Siblings Filed")` per [`rules/append-vs-modify.md`](../../rules/append-vs-modify.md)。
- **Non-blocking** — user skip / empty list 都不阻擋 Step 5 報告完成。

**沒有寫入權（#429）**：開任何 issue 之前先跑下面的區塊（`SIBLING_AUDIT` = 本來要寫進正文的稽核區塊）。不是 `sweep: write` 時照 [`references/third-party-target.md`](../../references/third-party-target.md)〈sister sweep〉：正文不寫、候選不開、只列進 Step 5 的報告；開到上游須使用者當次明確確認，`sweep: unattended` 時不問也不開。

```bash
SWEEP_ACCESS=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" access --repo "$GITHUB_REPO") || SWEEP_ACCESS=third-party
if [ "$SWEEP_ACCESS" != write ]; then
  [ -z "${SIBLING_AUDIT:-}" ] || printf '%s\n' "$SIBLING_AUDIT" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" record --repo "$GITHUB_REPO" --number "$NEW_ISSUE_NUMBER" --name linked-context-siblings.md \
    || echo "⚠ Step 4.7: 本機紀錄沒有寫成，候選只列在報告裡" >&2
  . "${CLAUDE_PLUGIN_ROOT}/scripts/lib/unattended-state.sh"
  ! is_unattended "$(git rev-parse --show-toplevel 2>/dev/null || pwd)" || echo "sweep: unattended"
fi
echo "sweep: $SWEEP_ACCESS"
```

**Default behavior (v2.72.0+)**: File by default per canonical §1.1。Skip requires 3-category taxonomy per canonical §1.4((a) unactionable / (b) infeasible / (c) blocked-on-external → filed with `parking-lot`（#316 收斂：`blocker:*` 從未建立過；`parking-lot` 是 actionability gate 的一級訊號，貼了即 parked）)。Escape hatch(`AI_LOW_BAR_ISSUE_FILING=false` env var / `# Disable IC_R011` CLAUDE.md flag)reverts to legacy 3-option ask per canonical §5。

> **Why light-touch deviation**: per canonical §6 eligibility table, `/idd-issue` is SHALL-tier but light-touch(filing-active moment) — default file still applies, but heuristic gating prevents double-prompt friction on clean single-issue invocations。

### Step 4.8: Split Umbrella SOP (v2.54+, #11)

**When applies**: 將 umbrella issue 拆分為 N sub-issues 的場景(例如 `ai_martech_global_scripts #502 → #536-#541`)。**不適用** atomic issue / 一般 sister sweep。Trigger heuristic:
- 使用者明說「split #X 為 N 個 sub-issue」/「拆 #X umbrella」
- 同 session 連續用 `/idd-issue` 建 ≥3 個都 reference 同一 parent #X

**Why mandatory pre-flight**: umbrella 的 scope 1/2/3 等可能在 split session 之前**幾天前**已 commit / 已歸檔成 spectra change → 若不檢查就 file,N 個 sub-issue 中可能有 X 個從一開始就該 retroactive close,浪費 audit + close 工(`#502` 案例為證)。

**Pre-flight checks (per sub-issue candidate)**:

```bash
# 1. Scan commits since umbrella created — match parent ref
UMBRELLA_DATE=$(gh issue view "$UMBRELLA" --json createdAt --jq .createdAt)
REF_RE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-ref.py" "$UMBRELLA") || { echo "✗ Step 4.8: '$UMBRELLA' is not an issue number" >&2; exit 1; }   # 有邊界的比對（#348）
git log --oneline -E --grep="$REF_RE" --since="$UMBRELLA_DATE"

# 2. Scan commits 用 sub-scope keyword
git log --oneline --grep "<sub-scope keyword from umbrella body>" --since="$UMBRELLA_DATE"

# 3. Scan spectra archive
ls openspec/changes/archive/ 2>/dev/null | grep -i "<keyword>"

# 4. Read commit message trailers (e.g. "(#$UMBRELLA scope N)")
SCOPE_RE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-ref.py" --then " scope" "$UMBRELLA") || exit 1
git log --oneline -E --grep="$SCOPE_RE" --since="$UMBRELLA_DATE"
```

任一 step 命中 → **AskUserQuestion**:

```
question: "Sub-issue candidate '<title>' 對應到 commit <hash> (<date>) — 已 shipped。怎麼處理?"
options:
  - file as retroactive tracker (close immediately with link to commit)
  - skip — work already done, no audit needed
  - file fresh (override, 表示 commit 不完整或要做 follow-up work)
```

**Audit trail**:不論選哪個,在 sub-issue body 加 `### Pre-flight scan` section（v2.54 起；標題本身不帶版本與 issue 號，#511）紀錄:
- 找到的 commits / archive entries
- 使用者選擇
- Reason

**Why this is SOP-only (不是新 skill / flag, per #11 diagnose option (c))**:
- Split umbrella 是**低頻** workflow,不值得新 skill 的 cognitive cost (per IDD anti-pattern: 「不在沒見過 N instance 之前抽 abstraction」)
- 防範動作是 mental check + 4 個簡單命令 — 寫進 SOP 即可,使用者背一次就會
- 若未來 ≥3 個重複 occurrences,自然演化為 `--split-from <#>` flag 或 dedicated skill

**Historical case**:`ai_martech_global_scripts #502` umbrella (2026-04-29 創建) split (2026-05-04) → #536/#537 為已 shipped (commit `7292219`, 2026-04-29) 工作,retroactive close 成本約 10 分鐘 audit + 2 個 closing summary。本 SOP 是該案例的 prevention 對策。

### Step 5: 回報並停止

輸出：issue number、URL、labels、type。labels 寫實際帶上的那幾個；create 時有 label 沒帶上（Step 3 的輸出有 `⚠ labels` 開頭的行），把原因一併寫出（#439）。
如果有 milestone：輸出 milestone name、URL、issue count。
Clarity：Step 4.6 之後還有沒回答的列時，列出那幾題（#422）。
baseline tag：Step 3.6 的輸出有 `⚠ auto_tag baseline:` 開頭的行時，寫明這張 issue 沒有打 baseline tag，並附上那一行的原因（#645）。

**#142 Safeguard 3 — label cache-sync hint（只在 Step 3.5 真的新建 label 時，即 `FRESH_LABEL_CREATED=1`；既有 label reuse 不印）**：

```
✓ Created label '$LABEL_NAME' (#$LABEL_COLOR) + assigned to issue #$NUMBER

ℹ  GitHub Web UI 的 label autocomplete dropdown 可能要 hard refresh (Cmd+Shift+R)
   才會在 issue filter 看到此 label。若 UI 顯示 "Invalid value $LABEL_NAME for label"
   —— 不是 bug，是 client-side autocomplete cache lag。filter 實際仍 work，
   gh CLI 仍可用 `--label $LABEL_NAME`。
```

> **為什麼 preventive**：新建 label 後第一個進 issue list 的人常看到「Invalid value … for label」就誤判 skill 出 bug（實測 Liu-thesis discussion label setup 踩過）。issue body 的 label field / API / CLI 全 work，純 UI cache lag。先講清楚省一次 debugging。

**回顯 render 的詮釋（v2.64.0+, #103）**：除了上面的 metadata，**必須**把 AI 自己*產出*的詮釋回顯給使用者 —— issue body 的 `## Type` / `## Expected` / `## Actual` 三段 + plain-language interpretation。使用者已給過的逐字「Original text」不重複貼。

> **為什麼**：建 issue 是一個 Foresay `run → report` 操作（見 repo `CLAUDE.md`「Reference Projects: Foresay」）。建 issue 可逆，不需要 confirm gate；但 report 必須陳述「我做了什麼」，不只「它在哪」。回顯 AI render 的詮釋，讓 misparse（AI 把意圖讀錯）一眼可抓，不用點進 URL 才發現。

> **⚠ CI / `/loop` callers (v2.64.0+, #107)**: Step 5 terminal output expanded from metadata-only (`number / URL / labels / type`) to also echoing the rendered `## Type` / `## Expected` / `## Actual` + plain-language interpretation. If your script hard-parses Step 5 output for the metadata fields only, add a `-m 1` / first-N-lines guard or grep specifically for the `issue.*#NNN.*created` line — the new echo paragraphs follow it. (Parallel precedent: `--no-multi-finding` CI warning below.)

提示下一步：`/issue-driven-dev:idd-diagnose #NNN`

> **Pre-implementation staging hand-off（#111，非綁定）**：若這是 design-heavy issue（預期會走 Plan / Spectra、方向未定），在 Step 5 摘要**額外印一行非綁定 pointer** —— `→ 若要先 brainstorm 對齊方向: superpowers:brainstorming`。這是**非綁定建議**：idd-issue **不** invoke `superpowers:brainstorming`，由使用者自行決定是否跟進（見 README「IDD ↔ superpowers stage mapping」）。

> **CRITICAL: 建立 issue 後必須停止。不要自動開始 diagnose 或 implement。**
> Issue 建立是人的決定點 — 人決定優先級、分配、時機。
> AI 不應該擅自開始解決問題。等使用者明確說「開始做」或呼叫 `idd-diagnose` 才繼續。

## Ordered Bundle Pattern(v2.52.0+)

當 N 個 issue 之間存在 **dependency 或 epic 關係**(schema 在 API 之前、phase 1 在 phase 2 之前、N 個 issue 同屬於一個 epic),用 bundle flags 一次成形;flag spec 完整定義見 [`references/bundle-flags.md`](../../references/bundle-flags.md)。

### 三種 GitHub-native bundle 模式對照

| 模式 | 順序強制 | GitHub UI 支援 | `idd-issue` 自動化 | 適合 |
|------|---------|---------------|------------------|------|
| **Parent + task list**(本 plugin 主推) | 手動標註 blocked by | ⭐⭐⭐ 渲染 sub-issues + 進度條 | `--parent` / `--bundle-mode` | 多數 ordered/unordered 情境 |
| **Native dependency**(GitHub 2024+) | ✅ 強制(UI 紅色 warning) | ⭐⭐⭐ 紅色 blocked banner | `--blocked-by` 自動嘗試 | 想要 hard gate 的依賴 |
| **Milestone**(分組,非依賴) | ❌ 不強制 | ⭐⭐ 列表 | Step 4.5 自動建(文件來源) | 鬆散順序、可平行 |

三軸正交:bundle 表達依賴、milestone 表達分組、group 表達跨 repo。一個 bundle 可以同時屬於 milestone。

### 三種使用情境

#### (a) 單 child 加進既存 parent

```bash
# parent #100 已存在,加第 4 個 child
idd-issue --parent 100 "Step 4: 接 email 通知"
# → 建 child #N + parent #100 task list 多一行 `- [ ] #N`(idempotent;重跑不會重複加)
```

加 dependency:

```bash
idd-issue --parent 100 --blocked-by 102 "Step 4: 接 email 通知"
# → child body 加 `> Blocked by #102`、嘗試 GraphQL native dep、parent task list entry 加 `(blocked by #102)` 註解
```

#### (b) 從零建完整 ordered bundle

```bash
idd-issue --bundle-mode ordered "做會員系統:建 schema; 加 API; 加 UI; 接 email"
# → 建 1 個 epic + 4 children
# → epic body task list 列出全部 4 個
# → child2 blocked by child1, child3 blocked by child2, child4 blocked by child3
```

無依賴版:

```bash
idd-issue --bundle-mode unordered "首頁優化:換 hero 圖; footer 對齊; 加暗色模式"
# → 建 epic + 3 children,純 task list,無 Blocked-by
```

#### (c) Retrofit:把已存在的散落 issue 重組成 bundle

沒有專屬 flag(超出本 change 範圍),手動兩步:

```bash
# 1. 建 epic + 編 task list 引用既存 issues
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create --repo "$GITHUB_REPO" --scrub-attested "$SCRUB_LEVEL" --title "[Epic] 會員系統" --body "## Children
- [ ] #101 (建 schema)
- [ ] #102 (加 API)
- [ ] #103 (加 UI)"

# 2. 對每個 child 補 Blocked-by 標註
idd-issue --blocked-by 101 ...   # 不行 — idd-issue 是建新 issue,不是 edit 既存
# Retrofit 真要做要直接 gh issue edit,或之後另開 proposal 加 idd-issue-edit-bundle 之類
```

### 設計理由:為什麼不另開 `/idd-bundle` skill

考慮過另開新 skill 但選擇加 flag 到 `idd-issue`:

1. **70% 重疊**:bundle 仍要 target resolution(Step 0.5)、attachment upload(Step 4)、mention validation(Step 2.6)、sister sweep(Step 4.7)。複製這些邏輯成本高
2. **漸進式採用**:`--parent` 可獨立用、`--blocked-by` 可獨立用、`--bundle-mode` 是高階組合;三 flag 各有獨立用途
3. **Skill 數量已多**:IDD 已 14+ skills;新增 skill 的 cognitive cost 不值得 ~30% 獨特功能

完整設計理由見 `openspec/specs/idd-issue-bundle/spec.md` 的 Decision §1。

### 反模式

| 想做的 | 為什麼不行 | 改用 |
|--------|-----------|------|
| 「建一個 issue 列 10 個 todo」 | issue 是工作單位,bundling 後沒辦法獨立 close / triage / verify | 10 個 issue + 1 個 epic(`--bundle-mode`)|
| 「先建 epic issue,子任務之後再說」 | epic 在 GitHub 不是原生概念,容易腐爛;沒 task list 的 epic 是空殼 | 建 epic 同時建至少 2 個 child(`--bundle-mode`)|
| 「用 `--parent` 跨 repo 串 issue」 | GitHub task list 跨 repo 不連動進度條,語意被破壞 | 用 `groups` 機制(primary + tracking + cross-link)|
| 「`--bundle-mode` + `--target group:<label>`」 | 兩種機制 mental model 不同(parent-child vs cross-repo cross-link) | 選一個,refuse 同時 set |

## Multi-finding source mode(v2.55.0+)

當 source(transcript / docx / pdf / pasted text)含 **≥2 個獨立 findings** 且部分對應到既存 issues(該 amend 而非建新),走 multi-finding source mode。auto-trigger,backward compat。

> **為什麼有這個 mode**:處理 multi-finding source 時 user 常需要「把 finding 分流:有些開新 issue、有些 amend 既存 #N」。沒這個 mode 時退化成手動跑 N 次 atomic skill 或手敲 `gh api PATCH`(失去結構化 audit trail)。Lesley research 2026-05-09 case:5 個 amendments 用 5 次 `gh api PATCH` 浪費 2.5 min + 失 audit。本 mode 把 batch routing + dispatch 升格 first-class。
>
> **與 bundle mode 區別**:bundle 是**explicit 多 issue creation**(user 已知道要建 N 個 issue + 依賴關係);multi-finding 是 **source-driven mixed routing**(從 source 自動抽 findings,部分新建部分 amend 既存)。**互斥** — 同時 set 兩個 flag refuse。

### Auto-trigger

Step 1 source extraction 後:

```
if len(extracted_findings) >= 2:
  enter multi-finding mode (Stage 1-4 below)
else:
  fall through to single-issue mode (existing behavior unchanged)
```

**Override flags**:

- `--multi-finding` — 強制進 mode 即使 detect 1 finding(罕見:user 知 source 含多 finding 但 AI 沒抽到)
- `--no-multi-finding` — 強制跳 mode 即使 detect ≥2 findings,把整個 source 當一個 issue body

兩 flag 同時 set → refuse。`--bundle-mode` + multi-finding mode 同時觸發 → refuse(見「Mutual exclusion」段落)。

**Flag conflict detection layering (v2.67.0+, #77 Gap 1 / P1.1)** — flag-conflict refusal fires at **different layers** depending on whether both conflicting values are statically known:

| Conflict | Refused at | Why |
|----------|-----------|-----|
| `--multi-finding` + `--no-multi-finding` (both explicit flags) | **Step 0 arg-parse** | Both values known statically — refuse immediately without paying Stage 1 source extraction cost (potentially 30s+ for large docx/srt). |
| `--bundle-mode <m>` + `--multi-finding` (both explicit flags) | **Step 0 arg-parse** | Same — both static. Refuse before adapter load. |
| `--bundle-mode <m>` + multi-finding auto-trigger | **Post-Stage 1** | Auto-trigger detection requires Stage 1 extraction to count findings (≥2 threshold). Can't refuse earlier without Stage 1 having run. |

The general principle: explicit flag pairs refuse at the earliest layer where both values are knowable; auto-trigger detection necessarily waits for the trigger condition to be observable.

> **⚠ Behavioral change for automated / CI callers (v2.55.0+)**: pre-v2.55.0, `idd-issue source.docx` always produced exactly one issue (whole source as body). v2.55.0+ auto-enters multi-finding mode when the source has ≥2 findings — so a CI pipeline or `/loop` script that relied on single-issue output will now silently get multi-finding dispatch. **Automated / unattended callers expecting the legacy single-issue behavior MUST pass `--no-multi-finding` explicitly.**

### 4-Stage Pipeline

```
Stage 1: Extract findings (AI)
   ↓
Stage 2: Per-finding picker (user × N, AI surface top-3 candidates)
   ↓
Stage 3: Batch preview (single confirmation)
   ↓
Stage 4: Dispatch (warn-continue + audit trail)
```

#### Stage 1: Extract findings

AI 從 source 抽 paragraph-level findings,每筆含:

- `finding_id`: 1-indexed integer
- `finding_quote`: **verbatim** original text(no AI rewording — 同 IC_R007 source-preservation 紀律)
- `summary`: AI 1-3 句描述 finding 在講什麼

Granularity 預設 paragraph-level。AI MAY 合併連續同主題段落、MAY 把含 2+ 主題的單段拆開。

**Anchor heuristics for reproducibility (v2.67.0+, #80 Gap 1 / P3.1)** — the MAY clauses above are necessary for fluid source-shape adaptation but allow same source run twice to yield different finding counts (which crosses the ≥2 auto-trigger threshold → mode-switch). Apply these defaults to bound LLM nondeterminism:

- **Default**: preserve original paragraph granularity (no merge / no split)
- **Only split** if paragraph contains ≥3 clearly distinct topics AND topics are mutually independent (each can be a self-contained finding)
- **Only merge** if 2 consecutive paragraphs are on the same topic AND combined length < 200 characters

These anchors do not eliminate LLM variance — they reduce it for the typical case while preserving MAY semantics for genuinely ambiguous sources.

**Source path validation (v2.67.0+, #77 Gap 5 / Security F4)** — Stage 1 entry MUST canonicalize source paths and refuse paths outside the repo work tree. Re-uses Step 1 adapter discipline (see [Step 1: 讀取來源並保留所有原始資料](#step-1-讀取來源並保留所有原始資料)) — multi-finding mode does NOT bypass it. A path like `../../etc/passwd` MUST be refused before any file read, preventing the file's contents from leaking into issue body / jsonl audit trail.

**Source type 沿用 Step 1 既有 adapter**:docx / pdf / Telegram / Apple Mail / Apple Notes / pasted-text / md / srt(v2.67.0+, #79 Gap 3 — srt 作為 first-class adapter,不再隱式 mapped 到 pasted-text)。Adapter 切換對 multi-finding mode 透明。

#### Stage 2: Per-finding picker

對每個 finding,AI 先 surface candidate issues,再讓 user 選 routing。

**Step 2a — AI compute keyword overlap**:

```bash
# Extract noun phrases from finding quote + summary
NOUN_PHRASES=$(extract_keywords "$finding")  # e.g. "schultz scale 12 items environmental"

# Search candidate issues
# #683: under a name the repository no longer has (renamed, transferred) a search answers zero results, no error
CUR=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/repo-current.py" --repo "$GITHUB_REPO") && [ -n "$CUR" ] && GITHUB_REPO="$CUR"
gh issue list --repo "$GITHUB_REPO" --state open \
  --search "$NOUN_PHRASES" --limit 30 --json number,title,body
```

**Step 2b — Score 計算**:

```
title_overlap     = |finding_keywords ∩ candidate_title_tokens|
body_overlap      = |finding_keywords ∩ candidate_body[:300]_tokens|
max_possible_score = title_token_count × 2 + min(body_token_count, 300) × 1   ← (v2.67.0+, #80 Gap 2 REQ-3)
score             = (title_overlap × 2 + body_overlap × 1) / max_possible_score
```

`max_possible_score` denominator uses the **finding's own keyword set** as the basis: `title_token_count` is the number of finding keywords matched against title-position; `body_token_count` is the number of finding keywords matched against body-position (capped at 300 chars to bound score-window). This normalization yields scores in `[0, 1]` consistently — same candidate produces same absolute score across invocations (#80 Gap 2 REQ-3 — previously undefined `max_possible_score` allowed different LLM interpretations to display 0.42 vs 0.84 for the same candidate).

Top-3 by score.

**Degenerate-case picker shape (v2.67.0+, #80 Gap 3 / REQ-3)** — `gh issue list --search` may return fewer than 3 candidates. Dispatch:

| N candidates | Picker shape |
|-------------:|--------------|
| 0 | Skip top-3 picker entirely. Go directly to `[Other]` second-level picker (`[New issue]` / `[Skip]` / `[Merge]` / `[Pick free-text #N]` + new `[Back to top-3]`) |
| 1 | Show 1 candidate + `[Other]` (2-option AskUserQuestion) |
| 2 | Show 2 candidates + `[Other]` (3-option AskUserQuestion) |
| ≥3 | Show top-3 candidates + `[Other]` (existing 4-option, unchanged) |

This is purely a picker-shape contract — score computation and ranking unchanged.

**Step 2c — 4-option AskUserQuestion picker**:

```
question: "Finding {N} of {M}: \"{finding_quote first 80 chars}...\""
options:
  - "#{X} ({score})"           ← top-1 candidate
  - "#{Y} ({score})"           ← top-2 candidate
  - "#{Z} ({score})"           ← top-3 candidate
  - "Other"                    ← expands to second-level picker
```

選 `Other` → second-level AskUserQuestion:

```
options:
  - "New issue"                ← go through Step 3 normal idd-issue flow
  - "Skip this finding"        ← drop, no dispatch
  - "Merge with another finding" ← see § Merge mechanism
  - "Pick free-text #N"        ← AskUserQuestion for typed N
  - "Back to top-3"            ← (v2.67.0+, #77 Gap 4 / P2.3) return to first-level picker — for users who entered Other by mistake or changed mind after seeing second-level options
```

**Step 2d — Routing intent disambiguation(picked existing #N)**:

```
question: "Finding goes to #{picked}. What action?"
options:
  - "comment"           ← append new comment to #picked
  - "edit body"         ← modify #picked body (when the finding shows the body is WRONG and the invoking user opened #picked, route to `/idd-edit issue:<N> --correct --section ...` instead — it archives the old text and checks the Original text quotation, #351; anyone else's issue body, or text under no heading, gets `/idd-comment --type correction` instead)
  - "update status"     ← call idd-update on #picked Current Status block
  - "skip — change my mind" ← back to picker
```

**Iron rule**: skill SHALL NOT auto-dispatch based on score。Routing 決定要 explicit user selection。

#### Stage 3: Batch preview

Stage 2 完成所有 findings 後 print 完整 dispatch table + single AskUserQuestion:

```
=== Multi-Finding Plan (10 findings → 8 actions, 2 skipped) ===
 1. [NEW]      "Schultz scale 12 items"               → /idd-issue
 2. [COMMENT]  "Lesley reputation 變 core IV"         → #14
 3. [EDIT]     "刪 H4-H6 cue hypotheses"              → #14
 4. [COMMENT]  "Conjoint paired-choice 重要性"         → #17
 5. [SKIP]     "(老師閒聊不相關)"                       —
 6. [NEW]      "問卷 §5b Schultz 加 12 題"             → /idd-issue
 7. [COMMENT]  "Prolific N=200-400 確認"               → #8
 8. [EDIT]     "JCP 1-study → 2-study budget"         → #6
 9. [MERGED:8] (combined into row 8)                   → #6
10. [COMMENT]  "Phase 4 dogfood 紀錄"                 → #48

[Execute all] [Edit row N] [Cancel]
```

原話不是使用者本人說的列，行尾標 `[third party]`（模型逐筆判斷，`[Edit row N]` 可改）；確認後的列數是 Stage 4.5 的 `THIRD_PARTY_FINDINGS`（#421）。

- `[Execute all]` → 進 Stage 4 dispatch
- `[Edit row N]` → re-invoke Stage 2 picker for row N only,其他 rows 保留;re-pick 完成後回 Stage 3 preview
- `[Cancel]` → 退出 skill,**no GitHub side effect**,**no jsonl written**

**Edit-row loop soft cap (v2.67.0+, #77 Gap 3 / P2.2)** — after >5 cumulative `[Edit row N]` selections in a single Stage 3 cycle, prepend an additional confirmation prompt:

```
question: "You've edited 6 rows in this Stage 3 cycle. The picker may be drifting from the source intent. What now?"
options:
  - "Continue editing"   ← reset the counter, keep going
  - "Execute all"        ← exit to Stage 4 dispatch
  - "Cancel"             ← discard run, no GitHub side effect
```

Soft cap (warn-not-block) — user can `Continue editing` to opt out. The 5-row threshold is empirical heuristic; rationale is "if reviewer keeps revisiting same dispatch table, signal is more likely 'wrong source extraction' than 'still picking'."

#### Stage 4: Dispatch with warn-continue

Stage 3 confirm 後 sequential 跑 N 個 action。**每個 `create`/`comment`/`edit` 都經
privacy-scrubbing choke-point wrapper（Step 0.6 / #202）派送,不直接 `gh issue …`** —
drafted body（含 footer）在 dispatch 前過 repo-aware privacy gate:

| Action | Command |
|--------|---------|
| `create` | `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create --repo "$GITHUB_REPO" --title ... --body ... --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}`(body 含 footer) |
| `comment` | `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" comment $N --repo "$GITHUB_REPO" --body ... --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}`(body 含 footer) |
| `edit` | `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit $N --repo "$GITHUB_REPO" --body "$NEW_BODY_WITH_FOOTER" --scrub-attested "$SCRUB_LEVEL" ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}` |
| `update` | call `idd-update` skill on #N |
| `skip` | no-op |
| `merged-into` | no separate dispatch(content 已在 partner action body) |

**Gate-block within warn-continue**：wrapper 在 `enforce` 未 confirm 或機械 net 命中時
回 non-zero（exit 3/4）→ 該 action 視同 **non-dispatched**（記 gate-block reason 進
in-memory entry），**不 abort** 後續 actions（與下方 warn-continue 契約一致）。

**Warn-continue contract** (refined per /idd-verify --pr 71 round 1 P1.4):

- Per-action result is accumulated into **in-memory** `RUN_LOG_ENTRIES` array, NOT directly to disk
- 成功:append entry with `issue_number` / `issue_url` / `comment_url` / `duration_ms`
- 失敗:append entry with `error` + `retry_hint`,**continue** to next action(不 abort)
- 全部 dispatch 完成 → 進 Stage 4.5 gate → gate 決定 jsonl 命運:
  - `committed` / `not-applicable` / `bypass-env-var` → materialize jsonl to disk (one-shot `jq -n ... > $JSONL_PATH`)
  - `add-exception` → materialize jsonl + commit with `.gitignore` change (5-line carve-out chain with `!.claude` parent re-include — universal across all fixable sources) in same dispatch
  - `skip-commit` → materialize jsonl locally, no `git add`
  - `abort` → write minimal `aborted: true` jsonl (v2.67.0+, #79 Gap 1 / P3.2 disposition (a)) recording `actions[]` already dispatched + `started_at` / partial `completed_at`. File exists → footer link is valid → collaborators viewing already-dispatched GitHub bodies don't get 404. **In-memory entries beyond the abort point are still discarded** — the file shows "this run was aborted with N partial actions", not a full audit of pre-abort intent
- Summary line is printed after gate completes (with continuity status appended)

**No rollback**: 已 dispatch 的 GitHub actions **不**回滾(每筆是 user-confirmed 意圖,不是 AI 推論)。失敗的 user 自行手動補 dispatch(`retry_hint` 在 in-memory entry 給 hint;只在 jsonl materialized 時持久化)。Abort 模式下 in-memory entries 也丟,user 看 dispatch summary 看到哪些已 dispatch 即可手動追蹤。

**Agent-crash recovery semantics (v2.67.0+, #77 Gap 6 / REQ-5)** — if the Claude agent crashes between Stage 4 dispatch and Stage 4.5 materialization, the in-memory `RUN_LOG_ENTRIES` array is lost. GitHub actions already dispatched (footer links written) but jsonl never materializes → partial audit trail.

**Documented as a known gap (not auto-recovered)**: the trade-off is between (a) persisting `RUN_LOG_ENTRIES` incrementally to a temp file (extra I/O on every Stage 4 step, write-on-failure semantics) and (b) accepting partial-trail-on-crash. v2.67.0+ chooses (b) — the failure mode is rare in interactive use, and the recovery action is observable: user sees GitHub bodies with footer links pointing to a jsonl file that doesn't exist (or doesn't have the dispatched action recorded).

Recovery workflow:
1. User notices footer link 404 (file doesn't exist) or grep'ing jsonl for the `comment_url` returns no match
2. User manually re-runs `/idd-issue --multi-finding <source>` from scratch — the dispatched GitHub actions are now duplicates of what the crashed run already did. Idempotency at GitHub side is the responsibility of the user (manual reconciliation).
3. Future enhancement (deferred): incremental persistence to `.claude/.idd/issue-runs/.<run_id>.partial.jsonl` flushed on each Stage 4 success/failure — would be N additional `fsync` calls per dispatch. Not implemented in v2.67.0+ pending observed need.

**Unattended-mode fallback for Stage 4.5 gate (v2.67.0+, #77 Gap 7)** — when `/loop` / CI / non-interactive callers run multi-finding mode without `IDD_JSONL_GITIGNORE_GATE=false`, the Stage 4.5 AskUserQuestion has no responder. Default fallback to prevent infinite hang:

```bash
# After the detection of Stage 4.5, before AskUserQuestion. The decision: the word the detection printed.
JSONL_GITIGNORE_DECISION='<DECISION>'
case "$JSONL_GITIGNORE_DECISION" in
  ask|committed|not-applicable|bypass-env-var|third-party-local) ;;
  *) echo "✗ Stage 4.5: JSONL_GITIGNORE_DECISION was not filled in, or is no word the detection prints: '$JSONL_GITIGNORE_DECISION'" >&2; exit 1 ;;
esac
. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/unattended-state.sh"
if [ "$JSONL_GITIGNORE_DECISION" = ask ] && { is_unattended "$(git rev-parse --show-toplevel 2>/dev/null || pwd)" || [ -n "${CI:-}" ]; }; then
  # /idd-all unattended chain（state file / env var per references/unattended-contract.md）
  # OR a CI environment. TTY check removed (#222 — always false in harness).
  # Auto-select "skip-commit" as the safest default — jsonl writes locally
  # but isn't committed, no .gitignore change. Audit trail still produced
  # locally for whoever runs the unattended job.
  JSONL_GITIGNORE_DECISION="skip-commit"
  echo "ℹ Stage 4.5 gate auto-defaulted to 'skip-commit' under unattended mode (unattended-contract signal / CI)." >&2
fi
echo "JSONL_GITIGNORE_DECISION=$JSONL_GITIGNORE_DECISION"
```

偵測印出 `ask` 時才跑這一段。它仍印出 `ask` 就照下面問人；印出 `skip-commit` 就不問，直接帶進決定的那個區塊。

The `IDD_JSONL_GITIGNORE_GATE=false` env var bypass remains the **explicit** escape hatch (1-line audit `bypass-env-var`); this unattended fallback is the **implicit** safety net for callers who forget to set it.

#### Stage 4.5: jsonl gitignore pre-flight gate (v2.58+, #55)

**Why this step**: D2 spec contract states "JSONL run log SHALL be committed to git by default". But repos that `.gitignore` the `.claude/` directory (common IDE-config pattern, e.g. `kiki830621/teaching_lesley`) silently swallow `.claude/.idd/issue-runs/<run_id>.jsonl` — `git status` shows nothing untracked, cross-machine continuity assumption broken. Gate detects + lets user decide BEFORE jsonl write.

**Rule**: Fires ONCE per dispatch batch (decision cached in `$JSONL_GITIGNORE_DECISION` for the run). Detection uses `git check-ignore -v` to honor all `.gitignore` precedence rules AND surface which source matched (repo `.gitignore`, `.git/info/exclude`, or global `core.excludesfile`) — the remediation strategy differs per source.

**Ordering invariant** (per /idd-verify --pr 71 round 1 P1.4): execution order is **dispatch → gate → materialize**:

1. **Stage 4 dispatch** loop iterates the planned `gh issue create/comment/edit` actions, accumulating each result (success / failure with `retry_hint`) into in-memory `RUN_LOG_ENTRIES` array — NOT to disk yet
2. **Stage 4.5 gate** fires AFTER the dispatch loop completes (or on early abort within the loop). Decides jsonl materialization fate per `JSONL_GITIGNORE_DECISION`
3. **Materialize**: only if gate decision is `committed` / `not-applicable` / `bypass-env-var` / `add-exception` / `skip-commit` / `third-party-local` does the jsonl actually get written via one-shot `jq -n ... > $JSONL_PATH`. `abort` discards in-memory entries and writes only a minimal jsonl marked `aborted: true`.

The name "Stage 4.5" indicates "gate fires after Stage 4 dispatch loop, before jsonl persistence". Already-dispatched GitHub actions are NOT rolled back on `abort` (they're committed user intent from Stage 3 confirmation) — and the jsonl lists them, marked `aborted: true`.

##### Detection (bash)

```bash
# RUN_ID format (v2.67.0+, #76): ISO-8601 with millisecond precision + UTC Z suffix.
# Pre-v2.67.0 second-precision format collided under parallel `/loop` / CI batch /
# two-terminal invocations — same-second invocations produced identical filename →
# silent audit-trail overwrite (D2 "per-invocation 一檔" contract silently violated).
# This is the irreversible-side-effect failure mode (#103 F4 Layer P vocabulary).
#
# Platform NOTE: GNU date supports `%3N` (millisecond truncation), but BSD date
# (macOS native `/bin/date`) does NOT — it silently emits the literal string
# `3N` instead of erroring. So `2>/dev/null || fallback` is NOT a working
# fallback chain on macOS. The correct dispatch is: try GNU `%3N`, then
# validate the output shape, fall through to nanosecond-then-truncate using
# `%N`-supporting platforms, then absolute fallback to `.000Z`.
RUN_ID_RAW="$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ 2>/dev/null || true)"
if [[ "$RUN_ID_RAW" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z$ ]]; then
  RUN_ID="$RUN_ID_RAW"   # GNU date with %3N succeeded
elif command -v python3 >/dev/null 2>&1; then
  # BSD date emitted literal "3N" or otherwise malformed — fall back to Python
  # which has UTC ms-precision via datetime stdlib on every platform.
  RUN_ID="$(python3 -c 'import datetime; print(datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.") + f"{datetime.datetime.now(datetime.timezone.utc).microsecond // 1000:03d}Z")')"
else
  # No python3 — last-resort `.000Z` second-precision (sortable, but defeats
  # the nonce-retry rationale below; user should install python3 for full
  # collision resistance).
  RUN_ID="$(date -u +%Y-%m-%dT%H:%M:%S.000Z)"
  echo "⚠ run_id falling back to .000Z second-precision (no GNU date %3N, no python3) — collision resistance reduced." >&2
fi
JSONL_PATH=".claude/.idd/issue-runs/${RUN_ID}.jsonl"

# Symlink check (v2.67.0+, #76 TOCTOU MEDIUM): predictable filename at known path
# means an attacker with local FS write access can pre-create the path as a symlink
# pointing at e.g. ~/.ssh/authorized_keys. `jq -n ... > $JSONL_PATH` truncate-writes
# follows symlinks → silent target clobber. Fail-closed before any write.
# Note: symlinking the issue-runs/ directory itself (e.g. to mount on different FS)
# is fine — only the per-run jsonl FILE must not pre-exist as a symlink.
if [ -L "$JSONL_PATH" ]; then
  echo "✗ ABORT: $JSONL_PATH exists as a symlink — refusing to truncate-write a symlinked audit artifact."
  echo "  This is a TOCTOU hardening gate (#76 v2.67.0+). Investigate before proceeding."
  exit 1
fi

# Collision-detect via noclobber (v2.67.0+, #76 P1 HIGH): even with ms-precision
# run_id, very tight parallel invocation (bash for-loop within same ms) could
# still collide. `set -C` causes redirect to fail if target exists — retry with
# random suffix. Combined with symlink-check above and ms-precision run_id, this
# closes the collision channel even under hostile concurrency.
#
# NONCE SPACE NOTE: bash `$RANDOM` is 15-bit (range 0-32767), NOT 16-bit.
# Birthday-paradox collision threshold within the same ms is therefore
# ~sqrt(32768) = ~181 concurrent invocations, not ~256. Second-collision
# abort defends; threat model is "audit overwrite", not "audit forge".
JSONL_WRITE_GUARD() {
  # Called at RUN-START (right after RUN_ID is set) to lock the canonical
  # filename used by all footer composition. NOT called at materialize phase —
  # mutating the path at materialize would invalidate the footer URLs already
  # written to GitHub bodies by Stage 4 dispatch (#79 Gap 1 disposition
  # depends on footer URL stability).
  if [ -e "$JSONL_PATH" ]; then
    local nonce
    nonce=$(printf '%04x' $(( RANDOM % 32768 )))   # bash $RANDOM is 15-bit
    RUN_ID="${RUN_ID%.???Z}-${nonce}"
    JSONL_PATH=".claude/.idd/issue-runs/${RUN_ID}.jsonl"
    echo "⚠ run_id collision detected, retrying with nonce suffix: $RUN_ID" >&2
    if [ -e "$JSONL_PATH" ]; then
      echo "✗ ABORT: jsonl write would clobber existing file even after nonce retry: $JSONL_PATH" >&2
      exit 1
    fi
  fi
}

# CRITICAL ORDERING (v2.67.0+ #76 fix + #79 Gap 1 dependency):
# Invoke JSONL_WRITE_GUARD HERE, BEFORE Stage 4 dispatch composes the footer
# URL. The footer URL `> **Run log**: .claude/.idd/issue-runs/<run_id>.jsonl`
# must point at the SAME path the materialize phase writes. If WRITE_GUARD ran
# at materialize phase only, a nonce-retry would mutate $JSONL_PATH AFTER
# Stage 4 dispatch baked the original path into footer URLs → footer 404.
# Running at run-start locks the canonical path; Stage 4 footer + Stage 4.5
# materialize + Stage 4.5 abort-path all use the same $JSONL_PATH variable.
JSONL_WRITE_GUARD

# >>> third-party-run-log
# #421：有 [third party] 的列，run log 只留本機，凌駕下面所有判定；沒設、不是數字、script 失敗都算（通用的閘是 #395）
# 在這同一個呼叫裡先寫 THIRD_PARTY_FINDINGS=<Stage 3 確認後標 [third party] 的列數>：shell 狀態不跨呼叫
TP_DECISION=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/run-log-local.sh" --count "${THIRD_PARTY_FINDINGS-}" --run-id "$RUN_ID" --path "$JSONL_PATH"); TP_RC=$?
case "$TP_RC" in
  0) [ -z "$TP_DECISION" ] || JSONL_GITIGNORE_DECISION="$TP_DECISION" ;;
  3) exit 1 ;;   # git would still take the run log: stop before it is written (the reason is above)
  *) JSONL_GITIGNORE_DECISION="third-party-local" ;;
esac
# <<< third-party-run-log

# Cache the gate decision for this dispatch batch — gate fires once, not per-issue.
if [ -z "${JSONL_GITIGNORE_DECISION:-}" ]; then
  # Escape hatch: env var bypass for CI / unattended runs.
  # Per /idd-verify --pr 71 round 1 P1.1 — must implement bypass in detection, not just doc-claim it.
  if [ "${IDD_JSONL_GITIGNORE_GATE:-}" = "false" ]; then
    JSONL_GITIGNORE_DECISION="bypass-env-var"
  # Outside git work tree? `git rev-parse` returns non-zero — gate is not applicable.
  elif ! git rev-parse --git-dir > /dev/null 2>&1; then
    JSONL_GITIGNORE_DECISION="not-applicable"   # not in a git repo; jsonl writes as local file, no commit attempt
  else
    # Run `git check-ignore -v` to also capture WHICH source matched (repo .gitignore vs global excludesfile).
    IGNORE_SOURCE=$(git check-ignore -v "$JSONL_PATH" 2>/dev/null)
    if [ -n "$IGNORE_SOURCE" ]; then
      # IGNORED — capture source for remediation strategy (agent reads $IGNORE_SOURCE in AskUserQuestion).
      # Example: ".gitignore:1:.claude/        .claude/.idd/issue-runs/test.jsonl"
      # Example: ".git/info/exclude:1:.claude/ .claude/.idd/issue-runs/test.jsonl"
      # Example: "/Users/X/.config/git/ignore:1:.claude/  .claude/.idd/issue-runs/test.jsonl" (global)
      # Example: ".claude/.gitignore:1:*       .claude/.idd/issue-runs/test.jsonl" (nested — UNSUPPORTED for add-carve-out)
      #
      # Classify the source so the agent can offer the right options:
      #   IS_NESTED_GITIGNORE=true  → carve-out in root .gitignore CANNOT override a nested
      #                               .gitignore (e.g. .claude/.gitignore). Per /idd-verify --pr 71
      #                               round 4 P1.2, empirically validated: a root-level rewrite
      #                               leaves the nested rule in force, jsonl stays ignored.
      #                               AskUserQuestion drops "Add carve-out" option → 2-option (skip/abort).
      #   IS_NESTED_GITIGNORE=false → root .gitignore, .git/info/exclude, or global core.excludesfile
      #                               — all fixable by writing the 5-line carve-out block into root
      #                               `.gitignore` (the `!.claude` parent re-include neutralizes any
      #                               outer source via git's last-matching rule).
      SOURCE_FILE=$(printf '%s\n' "$IGNORE_SOURCE" | awk -F: '{print $(1)}')
      IS_NESTED_GITIGNORE=false
      # ORDER MATTERS (per /idd-verify --pr 71 round 5 P1.2): the `*/.gitignore`
      # glob matches absolute paths like `/Users/X/.config/git/ignore` when
      # `core.excludesfile` is named `.gitignore`. Test absolute paths FIRST
      # so global excludesfile never falls into the nested branch.
      case "$SOURCE_FILE" in
        /*)                          IS_NESTED_GITIGNORE=false ;;  # absolute → global ignore (fixable by 5-line in root)
        .git/info/exclude)           IS_NESTED_GITIGNORE=false ;;  # repo-local but separate from .gitignore (fixable)
        .gitignore)                  IS_NESTED_GITIGNORE=false ;;  # root .gitignore (fixable)
        */.gitignore)                IS_NESTED_GITIGNORE=true  ;;  # nested .gitignore (NOT fixable from root)
        *)                           IS_NESTED_GITIGNORE=false ;;  # other repo-local → defensive fixable
      esac

      # Third-party clone detection (#193) — RECOMPUTED here. The IS_THIRD_PARTY
      # from Step 0.5.E does NOT survive into this gate: each fenced bash block runs
      # as a fresh shell, and on the config-exists path Step 0.5.E never runs at all
      # (walk-up config short-circuits it). The gate must derive third-party-ness
      # itself, exactly as it recomputes IS_NESTED_GITIGNORE above.
      GATE_ORIGIN=$(git remote get-url origin 2>/dev/null | sed -E 's#(\.git)?$##; s#.*[:/]([^/]+/[^/]+)$#\1#')
      GATE_SELF=$(gh api user --jq .login 2>/dev/null)
      IS_THIRD_PARTY=false
      if [ -n "$GATE_SELF" ] && [ -n "$GATE_ORIGIN" ] && [ "${GATE_ORIGIN%%/*}" != "$GATE_SELF" ]; then
        case "$(gh repo view "$GATE_ORIGIN" --json viewerPermission -q .viewerPermission 2>/dev/null)" in
          WRITE|MAINTAIN|ADMIN) IS_THIRD_PARTY=false ;;
          *)                    IS_THIRD_PARTY=true  ;;   # READ/TRIAGE/NONE/probe-fail → fail-safe
        esac
      fi
      # Agent branches at agent level (on $IS_THIRD_PARTY then $IS_NESTED_GITIGNORE)
      # — see AskUserQuestion section below.
      : # JSONL_GITIGNORE_DECISION set by user choice next
    else
      JSONL_GITIGNORE_DECISION="committed"   # not ignored, silent pass
    fi
  fi
fi
# what the footers, the question below and the block after it need: they run in a shell of their own (#414)
printf '%s\n' "RUN_ID=$RUN_ID" "JSONL_PATH=$JSONL_PATH" "JSONL_GITIGNORE_DECISION=${JSONL_GITIGNORE_DECISION:-ask}" \
  "IGNORE_SOURCE=${IGNORE_SOURCE:-}" "SOURCE_FILE=${SOURCE_FILE:-}" "IS_NESTED_GITIGNORE=${IS_NESTED_GITIGNORE:-}" "IS_THIRD_PARTY=${IS_THIRD_PARTY:-}"
```

| `JSONL_GITIGNORE_DECISION` value | Semantic |
|----------------------------------|----------|
| `committed` | jsonl path NOT ignored — proceed with normal write + commit |
| `not-applicable` | outside git work tree — jsonl written as local file, no commit attempt |
| `bypass-env-var` | `IDD_JSONL_GITIGNORE_GATE=false` set — same as `committed` but audit cites env var |
| `third-party-local` | a finding quotes a third party (#421): local only, in `.git/info/exclude`, overrides the rest |
| `ask` (→ enters AskUserQuestion) | ignored, source captured in `$IGNORE_SOURCE` for agent prose |

If decision is `committed` / `not-applicable` / `bypass-env-var` → silent pass with 1-line audit. **Stage 4 dispatch has already completed at this point** (per dispatch→gate→materialize ordering invariant above) — the gate is the green light for materializing the in-memory `RUN_LOG_ENTRIES` to disk as the jsonl file. No further dispatch work needed;proceed to materialization.

If detection found ignore shadow → enter the AskUserQuestion deliberation moment described next.

##### AskUserQuestion 3-option (prose — agent-level, NOT bash)

> **Why prose**: AskUserQuestion is a Claude Code agent-level tool, not a bash function. Embedding `AskUserQuestion(...)` inside bash was a category error caught in /idd-verify #47 P1 finding 2. Same pattern applies here — agent reads bash detection, branches at agent level on detection result, then handles deliberation as prose.

When detection returns "ignored", agent branches first on whether the working tree is a **third-party clone** (#193), then on `$IS_NESTED_GITIGNORE`:

**Case A-TP — third-party clone** (`$IS_THIRD_PARTY = true`, computed in the gate detection block above — origin owner ≠ you AND `viewerPermission ∉ {WRITE,MAINTAIN,ADMIN}`; recomputed at the gate because Step 0.5.E's variable does not survive into this shell) → **`Add carve-out` option is NOT offered**, regardless of `$IS_NESTED_GITIGNORE`. Writing the carve-out into the upstream's tracked `.gitignore` would pollute a repo you don't own — exactly what #192's third-party setup prevents — and with `pr_policy: never` you are not committing the run log anywhere anyway, so it stays local-only. 2-option prose:

> "Multi-finding dispatch will write run log to `.claude/.idd/issue-runs/<run_id>.jsonl`, but this is a third-party clone (`${SOURCE_FILE}` shadows `.claude/`). The run log stays local-only — IDD will not touch this repo's tracked `.gitignore`. Choose:"
>
> Options (default = first):
> - **`Skip commit (local-only)`** — write jsonl locally but don't `git add` (expected for a clone you don't own).
> - **`Abort`** — discard in-memory run log + write only a minimal jsonl marked `aborted: true`.

If NOT a third-party clone, branch on `$IS_NESTED_GITIGNORE`:

**Case A — `IS_NESTED_GITIGNORE=false`** (source is root `.gitignore`, `.git/info/exclude`, or global `core.excludesfile`) → 3-option prose:

> "Multi-finding dispatch will write run log to `.claude/.idd/issue-runs/<run_id>.jsonl`, but `${SOURCE_FILE}` shadows `.claude/` (D2 contract violated: jsonl can't reach git). Choose:"
>
> Options (default = first;agent emits `$IGNORE_SOURCE` in question so user can see WHICH gitignore source matched):
> - **`Add carve-out chain to .gitignore`** — rewrite repo `.gitignore` to replace bare `.claude/` with the 5-line carve-out block (`!.claude` parent re-include + `.claude/*` + `!.claude/.idd` + `.claude/.idd/*` + `!.claude/.idd/issue-runs`). The `!.claude` parent re-include neutralizes any outer ignore source (`.git/info/exclude` or global `core.excludesfile`) via git's last-matching rule. Idempotent (re-run safe via marker comment).
> - **`Skip commit (local-only)`** — write jsonl locally but don't `git add`;dispatch summary flags ⚠ cross-machine continuity gap + manual export command.
> - **`Abort`** — discard in-memory run log + write only a minimal jsonl marked `aborted: true`. Already-dispatched GitHub actions (gh issue create / comment / edit) remain (NOT rolled back per "No rollback" rule above).

**Case B — `IS_NESTED_GITIGNORE=true`** (source is a nested `.gitignore` such as `.claude/.gitignore`) → **`Add carve-out` option is NOT offered** (a root-level rewrite cannot override a nested `.gitignore`; the user must edit the nested source themselves or accept local-only). 2-option prose:

> "Multi-finding dispatch will write run log to `.claude/.idd/issue-runs/<run_id>.jsonl`, but nested `${SOURCE_FILE}` shadows it (D2 contract violated). A root-level `.gitignore` carve-out CANNOT override a nested `.gitignore` (git evaluates per-directory rules in scope; the nested file wins for paths beneath it). To use the Add-carve-out path you'd need to edit `${SOURCE_FILE}` yourself. Choose:"
>
> Options (default = first):
> - **`Skip commit (local-only)`** — write jsonl locally but don't `git add`;dispatch summary flags ⚠ cross-machine continuity gap + manual export command + `${SOURCE_FILE}` location.
> - **`Abort`** — discard in-memory run log + write only a minimal jsonl marked `aborted: true`. Already-dispatched GitHub actions remain.

Write the decision into the block below: the one the detection printed, or the user's choice (`add-exception`, `skip-commit`, `abort`). Every decision runs the block. The last line it prints is the decision that holds from here on: `add-exception` can fall back to `skip-commit`. `abort` ends the stage and prints no such line: its last lines say where the run log of the aborted run is. Exit 1 means nothing was decided and this call wrote no run log.

`abort` also needs the `RUN_ID` the detection printed and a JSON file, written with the Write tool: `{"source": …, "source_type": …, "total_findings": N, "actions": [ … ], "started_at": …}`, where `source` is the label after `sanitize_source_label()` and `actions` holds the actions dispatched so far. A `'` inside the path of that file is written `'\''`.

```bash
JSONL_GITIGNORE_DECISION='<DECISION>'
RUN_ID='<RUN_ID or none>'; RUN_FACTS='<FILE or none>'   # for abort; none for every other decision
case "$JSONL_GITIGNORE_DECISION" in
  "add-exception")
    # CRITICAL git limitation (per git docs):
    #   "It is not possible to re-include a file if a parent directory of
    #    that file is excluded. Git doesn't list excluded directories for
    #    performance reasons, so any patterns on contained files have no
    #    effect, no matter where they are defined."
    #
    # Empirically: single-line `!.claude/.idd/issue-runs/` does NOT work
    # when `.claude/` is excluded as a directory. We must rewrite `.claude/`
    # to NOT exclude the directory itself (use `.claude/*` pattern) and
    # carve out each parent dir on the path to issue-runs.
    #
    # ALWAYS-5-LINE BLOCK (per /idd-verify --pr 71 round 4 P1.1):
    # Multiple ignore sources can stack — root `.gitignore` may carry `.claude/`
    # AND `.git/info/exclude` (or global `core.excludesfile`) may also carry it.
    # `git check-ignore -v` only reports the highest-precedence source, so a
    # 4-line block that only handles the reported source still loses to a
    # lower-precedence source that emerges after we sed-out the root pattern.
    #
    # The fix: always emit the 5-line block. The leading `!.claude` line uses
    # git's last-matching rule to re-include `.claude/` regardless of any
    # outer ignore source. The downstream `.claude/*` keeps everything else
    # ignored, and the carve-out re-includes only the run-log path.
    # Empirically validated against {root .gitignore, .git/info/exclude, global,
    # global + root combined, .git/info/exclude + root combined} — all 5/5 pass.
    #
    # CALLER PRECONDITION: this case branch only runs when IS_NESTED_GITIGNORE=false.
    # Nested `.gitignore` (e.g. `.claude/.gitignore`) cannot be fixed from root —
    # the AskUserQuestion prose drops the Add-carve-out option in that case, so
    # we'll never reach here with a nested source.
    GITIGNORE_FILE=".gitignore"

    # A symlinked .gitignore is refused before anything of this branch writes (#825): `touch` would create what a
    # dangling link names, `.git/hooks/<name>` for one. The helper refuses it too (#447), but runs later.
    if [ -L "$GITIGNORE_FILE" ]; then
      echo "⚠ .gitignore is a symlink, so the carve-out is not written. Falling back to skip-commit: run log written locally but NOT committed." >&2
      JSONL_GITIGNORE_DECISION="skip-commit"
    else
    # rewrite_gitignore <command…>: .gitignore becomes the command's output, whole or not at all. The scratch file is a
    # new one beside it (a fixed `.gitignore.tmp` could be a tracked symlink, and `>` would write through it, #825);
    # cp gives it the mode of .gitignore, and it is renamed only when it is complete.
    rewrite_gitignore() {
      local tmp; tmp=$(mktemp "$GITIGNORE_FILE.idd-XXXXXX") || return 1
      cp -p "$GITIGNORE_FILE" "$tmp" && "$@" "$GITIGNORE_FILE" > "$tmp" && mv -f "$tmp" "$GITIGNORE_FILE" && return 0
      rm -f "$tmp"; return 1
    }
    GITIGNORE_OK=yes

    # Refactored onto the shared git-ignore-block.sh helper (#192 task 2).
    # Behavior-equivalent to the prior inline implementation: the helper's
    # re-include direction expands `.claude/.idd/issue-runs` into the SAME 5-line
    # carve-out chain (!.claude / .claude/* / !.claude/.idd / .claude/.idd/* /
    # !.claude/.idd/issue-runs) → identical `git check-ignore` results. The block
    # is now wrapped in BEGIN/END sentinels; a one-time migration strips any
    # pre-#192 OLD-format block so re-runs don't duplicate. (byte-equivalence was
    # provably impossible without coupling the generic helper to #55's exact
    # marker+comments format — see openspec design.md D4 amendment.)

    # (1) MIGRATION — strip any OLD single-marker #55 block (pre-#192 format:
    #     marker + rationale comments + the 5 pattern lines, no END sentinel). The
    #     state machine consumes marker → adjacent # comments → the known pattern
    #     lines, stopping at the final pattern; it never eats blank lines or
    #     unrelated comments (round-6 P1.1 user-content-preservation preserved).
    OLD_MARKER="# IDD multi-finding run log carve-out (idd-issue Stage 4.5, #55)"
    if grep -qxF "$OLD_MARKER" "$GITIGNORE_FILE" 2>/dev/null; then
      rewrite_gitignore awk -v marker="$OLD_MARKER" '
        function is_block_pattern(line) {
          return (line == "!.claude" \
               || line == ".claude/*" \
               || line == "!.claude/.idd" \
               || line == ".claude/.idd/*" \
               || line == "!.claude/.idd/issue-runs")
        }
        $(0) == marker { skip = 1; state = 1; next }
        skip && state == 1 {
          if ($(0) ~ /^#/) { next }
          if (is_block_pattern($(0))) { state = 2; next }
          skip = 0
        }
        skip && state == 2 {
          if ($(0) == "!.claude/.idd/issue-runs") { skip = 0; next }
          if (is_block_pattern($(0))) { next }
          skip = 0
        }
        { print }
      ' || GITIGNORE_OK=no
    fi

    # (2) Write the carve-out via the shared helper (idempotent BEGIN/END-sentinel
    #     block; re-include direction generates the parent-dir carve-out chain).
    #     Runs BEFORE the destructive bare-`.claude/` sed (#192 DA MEDIUM): the
    #     helper aborts (exit 2) on a corrupted block (BEGIN without END) or a
    #     refused target such as a symlinked .gitignore, and exits 1 when a write
    #     fails (#447); on abort
    #     `.gitignore` must NOT already be half-edited. CHECK the exit code —
    #     without it the branch falls through to "materialize + git add + commit",
    #     silently reports success, and leaves the run log uncommitted.
    if [ "$GITIGNORE_OK" = yes ] && touch "$GITIGNORE_FILE" && "${CLAUDE_PLUGIN_ROOT}/scripts/git-ignore-block.sh" \
         --target "$GITIGNORE_FILE" \
         --marker "IDD jsonl run-log carve-out (#55)" \
         --direction re-include \
         ".claude/.idd/issue-runs"; then
      # (3) Helper succeeded → remove any bare `.claude/` / `.claude` line
      #     (redundant with the `!.claude` re-include). Only after success, so a
      #     helper abort never leaves `.gitignore` half-edited.
      rewrite_gitignore sed -E '/^\.claude\/?$/d' || {
        echo "⚠ the bare .claude/ line could not be removed from .gitignore (the file is whole, the carve-out below it is written). Falling back to skip-commit: run log written locally but NOT committed." >&2
        JSONL_GITIGNORE_DECISION="skip-commit"
      }
      # .gitignore change is committed together with the jsonl materialization below
    else
      echo "⚠ the carve-out was not written to .gitignore (the message above says why: a failed write, a corrupted block, or a symlinked .gitignore)." >&2
      echo "  Falling back to skip-commit: run log written locally but NOT committed." >&2
      echo "  .gitignore left untouched by step 3; inspect it, then re-run to retry." >&2
      JSONL_GITIGNORE_DECISION="skip-commit"   # downstream materialize honors this → no git add
    fi
    fi
    ;;
  "skip-commit")
    # jsonl will be written but not `git add`ed — dispatch summary shows warning
    ;;
  "abort")
    # v2.67.0+ #79 Gap 1 disposition (a): write MINIMAL `aborted: true` jsonl with
    # actions already dispatched + partial timestamps. File EXISTS → footer link
    # written by Stage 4 to GitHub bodies is now valid (no 404). Already-dispatched
    # GitHub actions remain in flight — Stage 3 user confirmation, no rollback.
    #
    # In-memory entries beyond the abort decision point are still discarded —
    # the file shows "this run was aborted with N partial actions", NOT a full
    # pre-abort audit.
    #
    # The path is the one the detection locked and the footers name. A file that is there, or a link of that name, is
    # not written over (`set -C`: nor one that appears in between).
    [[ "$RUN_ID" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z?(-[0-9a-f]{4})?$ ]] \
      || { echo "✗ abort: RUN_ID was not filled in, or is not the one the detection printed: '$RUN_ID'" >&2; exit 1; }
    python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" file="$RUN_FACTS" || exit 1
    JSONL_PATH=".claude/.idd/issue-runs/${RUN_ID}.jsonl"
    if [ -e "$JSONL_PATH" ] || [ -L "$JSONL_PATH" ]; then
      echo "✗ abort: $JSONL_PATH is already there, and was not written over (did this block run before?)" >&2; exit 1
    fi
    RECORD=$(jq -ces --arg run_id "$RUN_ID" --arg completed "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
      if length == 1 then .[0] else error("the file does not hold one JSON value") end
      | if ([.source, .source_type, .started_at] | all(type == "string" and (test("\\A\\s*(<[^<>]*>\\s*)?\\z") | not)))
         and (.total_findings | type) == "number" and .total_findings >= 0 and (.actions | type) == "array"
      then {run_id: $run_id, aborted: true, source, source_type, total_findings, actions, started_at, completed_at: $completed, succeeded: 0, failed: 0, skipped: 0}
      else error("source, source_type, total_findings, actions or started_at is missing, was not filled in, or has the wrong type") end' "$RUN_FACTS") \
      && mkdir -p "${JSONL_PATH%/*}" && ( set -C; printf '%s\n' "$RECORD" > "$JSONL_PATH" ) \
      || { echo "✗ abort: the aborted run log was not written to $JSONL_PATH (the message above says why): the footer links point at no file" >&2; exit 1; }
    echo "Dispatch aborted at Stage 4.5 gate." >&2
    echo "Minimal aborted jsonl written: $JSONL_PATH" >&2
    echo "Already-dispatched GitHub actions remain — no rollback. Footer links in those bodies" >&2
    echo "now point at the aborted jsonl (valid file, aborted: true marker for downstream readers)." >&2
    exit 0
    ;;
  "bypass-env-var")
    # Env var bypass: silent skip the prompt, write jsonl with 1-line audit citing the var.
    # (Audit line emitted in dispatch summary template — see Stage 4.5 summary section.)
    ;;
  "not-applicable")
    # Outside git work tree: jsonl writes as local file, no commit attempted.
    # Dispatch summary shows "Not applicable" status (no continuity contract to violate).
    ;;
  "third-party-local")
    # #421: local only, never `git add`
    ;;
  "committed")
    # Standard path: jsonl path not ignored, write + commit normally.
    ;;
  *)
    echo "✗ Stage 4.5: JSONL_GITIGNORE_DECISION was not filled in, or is no decision: '$JSONL_GITIGNORE_DECISION'" >&2; exit 1 ;;
esac
echo "JSONL_GITIGNORE_DECISION=$JSONL_GITIGNORE_DECISION"
```

> **Why a 5-line carve-out, not a 1-line exception or a source-dependent 4/5 split**:
>
> - **1-line `!.claude/.idd/issue-runs/` exception doesn't work**: discovered empirically during this implementation's TDD reproduction (2026-05-11). git docs are explicit — "any patterns on contained files have no effect" when the parent directory is excluded.
> - **4-line block (no `!.claude`) is fragile**: when multiple ignore sources stack (root `.gitignore` + `.git/info/exclude`, or root + global `core.excludesfile`), `git check-ignore -v` only reports the highest-precedence one. After we sed-out the root pattern, a lower-precedence source emerges and the 4-line block can't reach the parent directory (per round-4 P1.1).
> - **5-line block (with `!.claude`) is universal**: the leading `!.claude` line uses git's last-matching rule to re-include `.claude/` regardless of any outer ignore source; the `.claude/*` and following carve-out lines keep everything except the run-log path ignored. Empirically validated against all stacked-source combinations.
> - **Nested `.gitignore` (e.g. `.claude/.gitignore`) is NOT supported by Add-carve-out**: a root-level rewrite cannot override a nested `.gitignore` (git's per-directory scope rules). The AskUserQuestion prose drops the Add-carve-out option in that case and offers skip/abort only.
>
> Marker comment line at top of block makes the rewrite idempotent on re-run.

##### Failure modes

| Scenario | `JSONL_GITIGNORE_DECISION` | Behavior |
|----------|---------------------------|----------|
| Outside git work tree | `not-applicable` | jsonl writes as local file, no commit attempt;dispatch summary "Status: not applicable (outside git work tree)" |
| `.claude/` not ignored | `committed` | silent pass — Stage 4 dispatch materializes jsonl normally + commits |
| Root `.gitignore` ignores `.claude/` + user picks Add carve-out | (user choice) | 5-line carve-out block appended to `.gitignore` (with idempotency marker);both `.gitignore` change and jsonl commit in dispatch |
| `.git/info/exclude` ignores `.claude/` + user picks Add carve-out | (user choice) | Same 5-line block written to **root `.gitignore`** (not `.git/info/exclude`). The `!.claude` line re-includes the parent dir via git's last-matching rule; outer source is neutralized |
| Global `core.excludesfile` ignores `.claude/` + user picks Add carve-out | (user choice) | Same 5-line block written to root `.gitignore` — repo-local override of global ignore via `!.claude` re-include |
| **Nested `.gitignore` (e.g. `.claude/.gitignore`) ignores `.claude/.idd/...`** | (user choice) | **Add carve-out option NOT offered** — root rewrite cannot override per-directory ignore. AskUserQuestion presents skip/abort + tells user the nested source path so they can edit it manually if desired |
| Ignored + user picks Skip commit (local-only) | (user choice) | jsonl written locally, no `git add`;dispatch summary flags ⚠ cross-machine gap + manual export command + ignore source path |
| Ignored + user picks Abort | (user choice) | In-memory run log discarded;only a minimal jsonl marked `aborted: true` is written;dispatch summary shows aborted;already-dispatched GitHub actions remain |
| Bypass via env var | `bypass-env-var` | `IDD_JSONL_GITIGNORE_GATE=false` → silent skip prompt (detection still runs for audit cite);1-line audit `Stage 4.5 gate bypassed (IDD_JSONL_GITIGNORE_GATE=false)` — for CI / unattended runs |
| `git check-ignore -v` parse failure | (fallback) | If `$IGNORE_SOURCE` empty or unparseable, default `IS_NESTED_GITIGNORE=false` (assume fixable source) — better to attempt the 5-line block than refuse all options |

### Audit trail(雙軌:footer + jsonl)

#### Per-action body footer

每個 dispatched issue body / comment 結尾(用 `---` separator)加:

```markdown
---
> **Surfaced via**: /idd-issue multi-finding mode <run_id> from `<source>`
> **Action**: {create|comment|edit|update} (v2.67.0+, #79 Gap 2 — reader can identify dispatch shape without cross-referencing jsonl)
> **Run log**: `.claude/.idd/issue-runs/<run_id>.jsonl` (may be invalid on abort/skip-commit — see Stage 4.5 disposition)
```

- `<run_id>`: ISO-8601 timestamp with millisecond precision + optional random suffix, e.g. `2026-05-10T17:00:00.123Z` or `2026-05-10T17:00:00-a3f9` (v2.67.0+, #76 — second-precision collides under parallel `/loop` / CI batch / concurrent terminals → silent audit-trail overwrite, the **irreversible side effect** failure mode added to Layer P vocabulary in v2.64.0 #103 F4)
- `<source>`: 源 file path(e.g. `communications/recordings/0509-research.srt`)或 `pasted-text:<first-30-chars>` — 注意 `<source>` 字面值通過 `sanitize_source_label()` 處理(see § Content sanitization contract below;v2.67.0+, #75 F2)

#### JSONL run log

`.claude/.idd/issue-runs/<run_id>.jsonl` 每次 invocation 一檔。**Commit 進 git**(不 gitignore),確保 cross-machine continuity。

> **CAUTION: `finding_quote` fields contain verbatim source content (per IC_R007 line 1007); treat as untrusted.** Verbatim quotes may contain control characters / ANSI escapes / bidi-override characters (U+202D-U+202E) that can hijack terminals when cat'ed. Sanitize before any human-facing display. The body-composition path uses a sanitized variant via `finding_quote_display`; jsonl preserves verbatim for audit fidelity. (v2.67.0+, #75 F1 + IC_R007 dual-track contract)

Schema:

```typescript
type RunLog = {
  run_id: string;          // ISO-8601 with millisecond precision + optional nonce, e.g. "2026-05-10T17:00:00.123Z" or "2026-05-10T17:00:00-a3f9" (v2.67.0+, #76 — sub-second collision-resistant)
  aborted?: boolean;       // (v2.67.0+, #79 Gap 1) present + true when Stage 4.5 user picked Abort; partial actions[] still recorded for audit trail consistency
  source: string;          // file path or "pasted-text:..."
  source_type: "docx" | "pdf" | "telegram" | "apple-mail" | "apple-notes" | "pasted-text" | "md" | "srt";  // (v2.67.0+, #79 Gap 3) "srt" added as first-class enum; transcript / subtitle sources adopting srt extension previously serialized as "pasted-text" via implicit adapter mapping
  total_findings: number;
  actions: Action[];
  started_at: string;      // ISO-8601 (millisecond precision)
  completed_at: string;    // ISO-8601 (millisecond precision; the log of an aborted run has whole seconds, `…T17:00:00Z`)
  succeeded: number;
  failed: number;
  skipped: number;
};

type Action = {
  finding_id: number;        // 1-indexed
  finding_quote: string;     // verbatim from source
  action: "create" | "comment" | "edit" | "update" | "skip" | "merged-into";
  issue_number?: number;
  issue_url?: string;
  comment_url?: string;
  duration_ms?: number;
  merged_from?: number[];    // present on primary entry of a merge: [partner_finding_id]
  merged_into?: number;      // present on partner entry (action="merged-into")
  error?: string;
  retry_hint?: string;
  reason?: string;           // for action="skip"
};
```

範例(Lesley case):

```jsonl
{"run_id": "2026-05-10T17:00:00", "source": "communications/recordings/0509-research.srt", "source_type": "pasted-text", "total_findings": 10, "actions": [
  {"finding_id": 1, "finding_quote": "Schultz scale 12 items detail", "action": "create", "issue_number": 50, "issue_url": "https://github.com/.../50", "duration_ms": 1234},
  {"finding_id": 2, "finding_quote": "reputation 變 core IV", "action": "comment", "issue_number": 14, "comment_url": "...", "duration_ms": 890},
  {"finding_id": 3, "finding_quote": "刪 H4-H6 cue hypotheses", "action": "edit", "issue_number": 14, "duration_ms": 1100, "merged_from": [4]},
  {"finding_id": 4, "finding_quote": "drop cue branch", "action": "merged-into", "merged_into": 3},
  {"finding_id": 5, "action": "skip", "reason": "user-decision"},
  {"finding_id": 6, "finding_quote": "問卷 §5b Schultz 加 12 題", "action": "create", "error": "GraphQL: rate limit", "retry_hint": "rerun gh-egress.sh create with same title manually"}
], "started_at": "2026-05-10T17:00:00", "completed_at": "2026-05-10T17:03:42", "succeeded": 4, "failed": 1, "skipped": 1}
```

### Content sanitization contract (v2.67.0+, #75)

Multi-finding mode handles user-controlled content (file contents, pasted text, filenames) at the boundary between three sinks with different threat models: jsonl audit file (cat-able terminal output), GitHub issue body / comment (markdown renderer), and CLI footer composition (display strings). Each sink has different sanitization rules — the IC_R007 verbatim contract (line 1007) was authored for the audit channel and must NOT be unilaterally violated for the GitHub channel.

#### Dual-track: jsonl verbatim vs GitHub display sanitized (#75 F1)

```
                     ┌─→ jsonl `finding_quote`           = verbatim (IC_R007)
verbatim source ─────┤   (CAUTION banner above schema)
                     └─→ GitHub body `finding_quote_display` = sanitized
                         - strip C0/C1 control chars (U+0000-U+001F, U+007F-U+009F except \n\t)
                         - warn-and-strip bidi-override (U+202A-U+202E + U+2066-U+2069)
                         - normalize CRLF → LF
                         - preserve all other Unicode (CJK, emoji, etc.)
```

**Implementation contract**:

- jsonl `actions[].finding_quote` MUST contain the verbatim source content (IC_R007 line 1007 compliance);文件 schema CAUTION banner makes the untrusted-content invariant readable from the file itself.
- GitHub-bound body composition MUST use the sanitized `finding_quote_display` variant. Sanitization is local to the dispatch path (Stage 4 body composition), not retroactive on the jsonl record.
- `finding_quote_display` does not appear in the schema TypeScript above because it never persists — it's a composition-time projection of `finding_quote`.

**Why dual-track instead of unilateral sanitize**: sanitizing `finding_quote` in the audit file would silently break IC_R007. If a downstream analysis needs to recover what the source literally contained (e.g. forensic / locale investigation), the jsonl is the source of truth. Verbatim + CAUTION banner is the IC_R007-conformant contract; sanitization happens at the rendering boundary, not the storage boundary.

#### Filename / source-label sanitization (#75 F2)

`<source>` footer substitution and any prose embedding of file paths / pasted-text excerpts MUST run `sanitize_source_label()`:

```bash
sanitize_source_label() {
  local raw="${1}"
  # v2.67.0+ #75 F2 — UTF-8-safe sanitization.
  #
  # CORRECTNESS: `tr -d '\200-\237'` operates at the BYTE level and would mangle
  # UTF-8 multibyte sequences (CJK / emoji / accented Latin). For example, the
  # byte 0x96 appears inside legitimate UTF-8 encodings of `文` (e4 b8 ad e6 96 87)
  # — stripping it corrupts the character. Use Python's Unicode-aware filter
  # for the C0/DEL/C1 + bidi-override strip; bash `tr` cannot do this safely.
  local stripped
  stripped=$(printf '%s' "$raw" | python3 -c '
import sys
raw = sys.stdin.read()
# Strip C0 controls (U+0000-U+001F) except newline (\n=U+000A) and tab (\t=U+0009),
# DEL (U+007F), C1 controls (U+0080-U+009F), and bidi-override / isolates
# (U+202A-U+202E + U+2066-U+2069 — Trojan-Source CVE-2021-42574 family).
out = []
for ch in raw:
    cp = ord(ch)
    if (0x00 <= cp <= 0x08) or (0x0B <= cp <= 0x0C) or (0x0E <= cp <= 0x1F):
        continue   # C0 controls except \n \t
    if cp == 0x7F:
        continue   # DEL
    if 0x80 <= cp <= 0x9F:
        continue   # C1 controls
    if (0x202A <= cp <= 0x202E) or (0x2066 <= cp <= 0x2069):
        continue   # bidi-override + directional isolates
    out.append(ch)
# Normalize CRLF / lone CR → LF
text = "".join(out).replace("\r\n", "\n").replace("\r", "\n")
sys.stdout.write(text)
' 2>/dev/null) || {
    echo "✗ ABORT: sanitize_source_label python3 step failed" >&2
    return 1
  }
  # Escape backticks (markdown code-fence escape prevention)
  stripped="${stripped//\`/\\\`}"
  # Reject `@[A-Za-z0-9-]+` tokens — defer to tagging-collaborators.md 5-step protocol
  # (rather than silently strip — silently stripping a legitimate `@scope/package.docx`
  # name corrupts the audit trail; refuse instead and force the caller to use the
  # documented mention path). Underscore intentionally included in the refuse pattern
  # — over-broad but conservative: GitHub logins don't allow `_`, so `@scope_name`
  # cannot be a real login, but the refusal prompts the caller to be explicit.
  if printf '%s' "$stripped" | grep -qE '@[A-Za-z0-9_-]+'; then
    echo "✗ ABORT: source label contains '@' mention pattern: '$stripped'" >&2
    echo "  Mentions MUST go through rules/tagging-collaborators.md 5-step protocol." >&2
    echo "  Either rename the source file to remove '@token' or pass --mention <login> explicitly." >&2
    return 1
  fi
  printf '%s' "$stripped"
}
```

**Implementation note**: bash `tr -d '\200-\237'` (LC_ALL=C or default) strips at the byte level and would corrupt UTF-8 multibyte sequences. The Python implementation operates on code points (Unicode-aware) and preserves CJK, emoji, accented Latin characters, etc. — only the targeted control characters and bidi-override code points are removed. Empirically validated: `中文` (U+4E2D U+6587) passes through unchanged; `Schultz scale\x9F12 items` has the C1 byte stripped but `Schultz scale12 items` (and any non-Latin content) preserved.

All footer composition paths (Stage 4 dispatch — `create` / `comment` / `edit`) MUST pass `<source>` through this helper before embedding in body markdown. Mention-validation cross-references the canonical [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md) 5-step protocol — multi-finding mode does NOT bypass it.

#### jq invocation pattern mandate (#75 F8)

JSONL write and any body-composition that interpolates user content MUST use `--arg` / `--argjson` parameter binding, never string interpolation:

```bash
# REQUIRED (#75 F8 — safe parameter binding)
jq -n \
  --arg run_id "$RUN_ID" \
  --arg source "$SOURCE" \
  --argjson total "$TOTAL_FINDINGS" \
  --argjson actions "$ACTIONS_JSON" \
  '{run_id: $run_id, source: $source, total_findings: $total, actions: $actions}' \
  > "$JSONL_PATH"

# REFUSED — string interpolation (JSON injection)
# jq -n "{run_id: \"$RUN_ID\", source: \"$SOURCE\"}" > "$JSONL_PATH"
```

The spec uses `--arg` for strings (jq quotes them as JSON strings automatically) and `--argjson` for already-encoded JSON values (numbers / arrays / objects produced upstream). String interpolation into the jq filter is vulnerable to JSON injection when user-controlled values contain `"` / `\` / control characters — the bug class jq's parameter binding exists to prevent.

### Merge mechanism(二方 only)

Stage 2 picker 選 `[Merge with another finding]` 觸發 inline sub-prompt 流程:

**Partner eligibility set (v2.67.0+, #77 Gap 2 / P2.1)** — formal definition consolidating the rules previously scattered 18 lines apart in this section:

```
partner_eligible_set = {f | f.id > current_id
                          AND f.id NOT IN merged_into_set
                          AND f.id NOT IN already_routed_set}

where:
  current_id          = the finding triggering merge picker
  merged_into_set     = findings already participating as merged-into a primary (cannot be re-merged)
  already_routed_set  = findings already assigned an action in Stage 2 (not "remaining unprocessed")
```

Pickers SHALL surface candidates from this set only; refusing to include in-eligible findings prevents the three-way+ merge scenarios that MVP doesn't support.

```
Step 1 — partner picker (4-option):
  question: "Merge finding {current} with which?"
  options: [{candidate-1}] [{candidate-2}] [{candidate-3}] [Other]
  - candidates ∈ partner_eligible_set (per formal definition above)
  - Other → free-pick by finding_id (still subject to eligibility check; refused if violates set)

Step 2 — combined target picker (4-option):
  question: "Merged {current}+{partner} should go to..."
  options: [#X] [#Y] [New issue] [Skip]
  - top-3 candidates 用 combined keyword overlap recompute

Step 3 — routing intent (if picked existing #N):
  same as Stage 2d
```

**Operational semantics**:

- Partner 條目在 jsonl 寫 `action: "merged-into"` + `merged_into: <primary_id>`,**無** issue_url(不 dispatch)
- Primary 條目 dispatch 一個 combined comment / edit / new issue,body 含 partner + primary 的 quote + 各自 summary
- JSONL 雙向可追溯:`merged_from: [<partner_id>]` in primary,`merged_into: <primary_id>` in partner

**Three-way+ merge limit**:已被 merged 的 finding **不能**再被選為新 merge partner — refuse with explanation message。MVP 限二方;三方+ 列為 future enhancement。

### Mutual exclusion (vs `--bundle-mode`)

```text
if BUNDLE_MODE_FLAG_SET AND multi_finding_triggered:
  abort with: "✗ refuse: --bundle-mode 和 multi-finding mode 互斥
    bundle 是 explicit ordered/unordered 多 issue creation;
    multi-finding 是 source-driven mixed routing(包含 amend existing)。
    請選一個。"
```

### Cross-reference 對應 atomic skills

當 user 用 `/idd-comment #14` 想批次 comment 多筆內容時,SKILL.md 引導改走本 mode:「For batch commenting from source document with multiple findings, use `idd-issue` multi-finding mode (auto-triggers when source contains ≥2 findings)」。同樣對 `idd-edit` / `idd-update`。

### Backward compatibility 保證

既有 invocation 行為**完全不變**:

| Invocation | Behavior |
|-----------|----------|
| `idd-issue "text"` | Single-issue(unchanged)|
| `idd-issue source.docx` 1 finding | Single-issue(unchanged)|
| `idd-issue source.docx` ≥2 findings | **Auto-trigger multi-finding mode** |
| `idd-issue --multi-finding "text"` | **Force multi-finding mode** |
| `idd-issue --no-multi-finding source.docx` | Force single-issue,whole source 變 1 issue body |
| `idd-issue --bundle-mode ordered "..." source.docx (multi)` | **Refuse mutual exclusive** |
| 任何既有 flag(`--target` / `--mention` / `--parent` / `--blocked-by` / `--no-upload` / `--cwd`) | unchanged |

### Step 0 Bootstrap Stage Task List 條件 task

**僅在 multi-finding mode 觸發時** create 以下 5 個 stage tasks(同既有 bundle-mode 條件 task pattern):

```
TaskCreate(name="extract_findings", description="Stage 1: source 抽 paragraph-level findings,verbatim quote + AI summary,寫入 internal state")
TaskCreate(name="per_finding_picker", description="Stage 2: 對每個 finding 跑 4-option AskUserQuestion picker,top-3 + Other expand")
TaskCreate(name="batch_preview", description="Stage 3: print full dispatch table,AskUserQuestion [Execute all][Edit row N][Cancel]")
TaskCreate(name="dispatch_with_warn_continue", description="Stage 4: sequential gh actions,失敗 log to jsonl 不 abort,寫 footer")
TaskCreate(name="merge_handler", description="Stage 2 inline sub-flow handler:partner picker → combined target picker → intent disambiguation,JSONL merged_from/merged_into")
```

不 trigger 時(single-issue mode)不 create 這些 task。

### Examples

#### Example 1: Lesley 0509 transcript

```bash
$ idd-issue communications/recordings/0509-research.srt --target kiki830621/teaching_lesley
→ Auto-trigger multi-finding mode (10 findings extracted)

Stage 2: per-finding picker × 10
  Finding 1 of 10: "Schultz scale 12 items detail..."
    [#15 (0.42)] [#14 (0.31)] [#17 (0.28)] [Other]
    user picks → [Other] → [New issue] → routed: NEW
  Finding 2 of 10: "reputation 變 core IV..."
    [#23 (0.78)] [#14 (0.62)] [#17 (0.41)] [Other]
    user picks → #23 → intent [comment] → routed: COMMENT to #23
  ... (8 more)

Stage 3: batch preview
  === Plan (10 findings → 8 actions, 2 skipped) ===
   1. [NEW]      ...                                  → /idd-issue
   2. [COMMENT]  "reputation 變 core IV"              → #23
   3+4. [EDIT-MERGED] "drop H4-H6 + reframe"          → #14
   ...
  [Execute all]

Stage 4: Dispatch
  ✓ Created issue #50 (1234ms)
  ✓ Posted comment to #23 (890ms)
  ✓ Edited #14 body (1100ms, merged_from: [4])
  ⚠ Failed to create issue from finding 6: rate limit (retry_hint logged)
  ...
Stage 4.5: jsonl gitignore pre-flight
  ✓ Run log path NOT gitignored — committing as-is (D2 contract preserved)
  Summary: 7 succeeded, 1 failed, 2 skipped
  Run log: .claude/.idd/issue-runs/2026-05-10T17:00:00.jsonl
    Status: committed
```

When `.gitignore` shadows `.claude/`, Stage 4.5 surfaces the ignore source + user choice in the same summary block. The carve-out always emits the same universal 5-line block (per round-5 fix), so the summary line doesn't vary by source:

```
Stage 4.5: jsonl gitignore pre-flight
  ⚠ Detected: .gitignore:1:.claude/  shadows run log path
  ✓ User chose: Add carve-out chain to .gitignore
  Summary: 7 succeeded, 1 failed, 2 skipped
  Run log: .claude/.idd/issue-runs/2026-05-10T17:00:00.jsonl
    Status: committed (added universal 5-line carve-out chain to .gitignore — `!.claude` parent re-include neutralizes outer source)
```

Global `core.excludesfile` and `.git/info/exclude` sources produce the same outcome (same 5-line block written to root `.gitignore`). Only the `Detected:` line differs:

```
Stage 4.5: jsonl gitignore pre-flight
  ⚠ Detected: ~/.config/git/ignore:3:.claude/  (global core.excludesfile)
  ✓ User chose: Add carve-out chain to .gitignore
  Summary: 7 succeeded, 1 failed, 2 skipped
  Run log: .claude/.idd/issue-runs/2026-05-10T17:00:00.jsonl
    Status: committed (added universal 5-line carve-out chain to .gitignore — `!.claude` parent re-include neutralizes global ignore)
```

Nested `.gitignore` (e.g. `.claude/.gitignore`) cannot be fixed from root — Add-carve-out option is not offered. Summary shows the nested source + a complete carve-out hint (single-line exception does NOT work per git docs — the parent directory of the run log path is still excluded, so any single-line `!.idd/issue-runs/<file>` rule has no effect). The manual fix mirrors the same chain-style pattern we use in root `.gitignore`, but with paths relative to the nested file's directory:

```
Stage 4.5: jsonl gitignore pre-flight
  ⚠ Detected: .claude/.gitignore:1:*  (nested .gitignore — root carve-out cannot override)
  ⚠ User chose: Skip commit (local-only)
  Summary: 7 succeeded, 1 failed, 2 skipped
  Run log: .claude/.idd/issue-runs/2026-05-10T17:00:00.jsonl
    Status: ⚠ local-only (nested .gitignore shadows path; cross-machine continuity disabled)
    Manual fix: edit .claude/.gitignore — single-line `!...` exceptions DO NOT WORK here
      (parent .idd is still excluded by `*` per git's "parent dir excluded" rule).
      Append the chain instead (paths relative to .claude/ since that's where the
      nested .gitignore lives, and note the trailing slashes on directory patterns
      + the explicit glob on issue-runs/* — empirically validated 2026-05-11):

        !.idd/
        .idd/*
        !.idd/issue-runs/
        !.idd/issue-runs/*

      Then commit both `.claude/.gitignore` and the jsonl file.
```

```
Stage 4.5: jsonl gitignore pre-flight
  ⚠ Detected: .gitignore:1:.claude/  shadows run log path
  ⚠ User chose: Skip commit (local-only)
  Summary: 7 succeeded, 1 failed, 2 skipped
  Run log: .claude/.idd/issue-runs/2026-05-10T17:00:00.jsonl
    Status: ⚠ local-only (gitignored by .claude/ pattern, cross-machine continuity disabled)
    Manual export: cp .claude/.idd/issue-runs/2026-05-10T17:00:00.jsonl <path-outside-.gitignore>
```

```
Stage 4.5: jsonl gitignore pre-flight
  ⚠ Detected: .gitignore:1:.claude/  shadows run log path
  ✗ User chose: Abort
  Summary: dispatch aborted — 3 issues dispatched before gate (NOT rolled back)
  Run log: .claude/.idd/issue-runs/2026-05-10T17:00:00.jsonl (minimal, marked aborted: true)
```

```
Stage 4.5: jsonl gitignore pre-flight
  → Bypassed: IDD_JSONL_GITIGNORE_GATE=false (CI/unattended mode)
  Summary: 7 succeeded, 1 failed, 2 skipped
  Run log: .claude/.idd/issue-runs/2026-05-10T17:00:00.jsonl
    Status: gate bypassed via env var — jsonl written per existing logic (may be silently gitignored)
```

```
Stage 4.5: jsonl gitignore pre-flight
  → Not applicable: outside git work tree
  Summary: 7 succeeded, 1 failed, 2 skipped
  Run log: .claude/.idd/issue-runs/2026-05-10T17:00:00.jsonl (local file, no commit attempted)
    Status: not applicable
```

#### Example 2: Single finding source — fall through

```bash
$ idd-issue short-note.docx
→ Stage 1: 1 finding extracted
→ Multi-finding mode NOT triggered
→ Fall through to existing single-issue creation flow
✓ Created issue #51
```

#### Example 3: Bundle mode + multi-finding source — refuse

```bash
$ idd-issue --bundle-mode ordered transcript.srt
→ Stage 1: 8 findings extracted
✗ refuse: --bundle-mode 和 multi-finding mode 互斥
  bundle 是 explicit ordered/unordered 多 issue creation;
  multi-finding 是 source-driven mixed routing(包含 amend existing)。
  請選一個。
```

### 設計理由 — 為什麼不另起 sibling skill?

考慮過開新 `/idd-fanout` 或 `/idd-triage` skill 但選 mode 擴展 `idd-issue`:

1. **70% 重疊既有 idd-issue logic**:source adapter / target resolution / mention validation / attachment upload / sister sweep / milestone assignment 都要 reuse,複製一份成本高
2. **Bundle mode 已是同類 prior art**:v2.52.0 把 bundle 做成 idd-issue 內部 mode(`--bundle-mode` flag),user 心智模型已建立「idd-issue 是 filing entry point,有多種 mode」
3. **避免 skill 數量爆炸**:IDD 已 14+ skills,新增 cognitive cost 不值得 ~30% 獨特功能
4. **Naming controversy 自然消解**:不需起 new noun(fanout/dispatch/triage),descriptive 命名「multi-finding source mode」即可

設計 trade-off 完整紀錄見 `openspec/changes/add-multi-finding-source-mode-to-idd-issue/design.md` D1-D7。

## 來源文件規則

### One Point = One Issue

- **每個要點**獨立建一個 issue
- **不合併** — 類似主題也分開
- **不跳過** — 重複可以之後關，遺漏 = 遺忘
- 處理完畢後驗證：`文件要點數 == 建立的 issue 數`

## Next Step

建立 issue 後，進入 `diagnose`：

```
/issue-driven-dev:idd-diagnose #NNN
```
