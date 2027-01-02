---
name: idd-config
user-invocable: false
description: |
  管理 IDD 的 target-repo config（`.claude/issue-driven-dev.local.json`）。
  四個 subcommand：show（預設）/ init / validate / which。
  按 [config-protocol](../../references/config-protocol.md) 操作；不開 issue、不改其他狀態。
  Use when: 第一次 setup、看當前 target、debug monorepo predicate routing、驗證 schema 合法。
  防止的失敗：跑 idd-issue 才發現 config 缺、predicate 寫錯只在實際 issue 創建時才報、不知 cwd 落在哪個 candidate / group。
argument-hint: "[show | init | validate | which]"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(jq:*)
  - Bash(cat:*)
  - Bash(test:*)
  - Bash(find:*)
  - Read
  - Write
  - AskUserQuestion
---

# /idd-config — 管理 IDD Target Repo Config

`.claude/issue-driven-dev.local.json` 的獨立管理入口。把原本散落在 `idd-issue` Step 0.5、`idd-list` 開頭的 config 邏輯抽出來，讓 setup / inspect / validate 可獨立呼叫。

> **Cloud session（#416）**：在 Claude Code 雲端 session（`CLAUDE_CODE_REMOTE=true`）裡，GitHub GraphQL 被封鎖；本 skill 的 bash 區塊自己處理，照原文執行，**不要**自己改寫（同 `idd-close`）。對照與原因見 [`references/claude-code-remote-tools.md`](../../references/claude-code-remote-tools.md)。
>
> 四個子指令的打法與判準和本機相同（#960）。雲端只有下表的不同，封閉列舉，不得依性質相似類推：
>
> | 子指令 | 雲端 session |
> |---|---|
> | `show`、`which` | origin 是這個 session 的 git 代理（127.0.0.1 或 localhost）時，`find-idd-config.sh` 把它讀成 github.com 上的 repo |
> | `init` 的偵測 | 讀不到 repo、或 GitHub 沒有說你對它的權限時，印 `Init stopped: …`，停下。不套用「當成別人的 repo」那條預設，不寫任何檔案，也不動 `.git/info/exclude` |
> | `init` 寫檔之前 | 多跑第 3 步的區塊：origin 就是目標、也沒有別的設定要寫時不建檔；要建檔時先說明它會不會留到下一個 container |
> | `validate` 查 repo | 沒有接到這個 session 的 repo 印「這個雲端 session 看不到，沒有檢查」：不是警告，也不算失敗 |

## 為什麼要有這個 skill

在 `idd-config` 出現之前：

| 場景 | 唯一做法 |
|------|---------|
| 第一次 setup | 跑 `/idd-issue` 觸發 fork-detection 寫 config（必須順便建一個 issue 才能 setup） |
| 看現在 target | `cat .claude/issue-driven-dev.local.json`（要記得 path） |
| 驗證 monorepo predicate | 跑 `/idd-issue` 才知道 predicate 解析到哪 |
| 切換 candidate / group | 手寫 JSON |

每個都要繞 `idd-issue`、或手動編輯 JSON。`idd-config` 提供**不創 issue、不改 GH 狀態**的純 config 操作介面。

## 範圍（Phase 1，最小可用）

- `show`（沒 args 時的預設）
- `init`
- `validate`
- `which`

> **Submodule boundary (#162)**：`which` 執行時同時跑 `scripts/lib/resolve-submodule-route.sh`（source 後呼叫 `resolve_submodule_route <submodules值>`）並顯示偵測結果 — cwd 在 submodule 內時，顯示將路由到 submodule origin 還是 parent config（依 `submodules` key，預設 `auto`）。

**不做**（v2 再加）：
- `set-target` / `add-candidate` / `add-group` / `remove-*` 等 mutating subcommands（先用直接編輯 JSON）
- 全局 config（`~/.claude/issue-driven-dev.global.json`）— config-protocol 目前 only walked-up local config

## 設定檔與 target（`show`、`which`、`validate` 共用）

設定檔與 target 用這個區塊查，不自己往上找（`scripts/find-idd-config.sh` 是唯一的實作，#830）：

```bash
FIND="${CLAUDE_PLUGIN_ROOT}/scripts/find-idd-config.sh"
CONFIG_PATH=$(bash "$FIND" path); RC=$?
[ "$RC" -le 1 ] || exit "$RC"      # 2、3：查不出來，原因在 stderr
TARGET=$(bash "$FIND" repo); RC=$?
[ "$RC" -le 1 ] || exit "$RC"
SOURCE=$(bash "$FIND" repo --source 2>/dev/null)     # target 從哪裡來：設定檔的路徑，或 origin
echo "config=${CONFIG_PATH:-none}"
echo "target=${TARGET:-none}"
echo "source=${SOURCE:-none}"
```

- `config` 是生效的 JSON 設定檔。`source` 是 target 的來源，把它一起告訴使用者：JSON 設定檔的路徑、舊的 `.claude/issue-driven-dev.local.md`（只有它的 `github_repo` 會被讀），或 `origin`。
- `config=none` 而 `target` 有值：沒有 JSON 設定檔，target 取自 `source` 那一個。這不是錯誤，照樣把 target 印給使用者。
- 結束碼 2、3：把 stderr 的原因轉告使用者，停下，不猜 target。

## Subcommand 規格

### `show`（預設）

不傳 args、或傳 `show`：列出當前 cwd 解析到的 config + 來源 + resolved target。

```bash
/idd-config           # 等同 /idd-config show
/idd-config show
```

#### Steps

```
TaskCreate(name="show_walk_config", description="跑〈設定檔與 target〉的區塊（新路徑 .claude/.idd/local.json 優先,legacy 次之,#195）")
TaskCreate(name="show_resolve_target", description="若有 candidates/groups，跑 path-class predicate 解析 tentative target")
TaskCreate(name="show_print", description="輸出 config path / target 的來源 / github_repo / tracking_upstream / candidates / groups / resolved")
```

#### Output 範例

```
=== IDD Config (cwd: /Users/che/Library/CloudStorage/Dropbox/...) ===

Config file:    /Users/che/Library/CloudStorage/.../.claude/issue-driven-dev.local.json
Format:         JSON (legacy MD format also supported, see config-protocol.md)

Default target: kiki830621/collaboration_guo_analysis
Tracking upstream: (none)
Attachments release: attachments

Candidates: (none)
Groups: (none)
ask_each_time: false

Resolved for current cwd: kiki830621/collaboration_guo_analysis (default github_repo)
```

若無 config：

```
=== IDD Config (cwd: ...) ===
No config found for this repository.
Resolved for current cwd: kiki830621/collaboration_guo_analysis (origin remote)
Run `/idd-config init` to create one when the target is another repository or you need other settings.
```

只有舊的 `.md` 時（`config=none`，`source` 是那個 `.md`）：

```
=== IDD Config (cwd: ...) ===
Config file:    /Users/che/.../.claude/issue-driven-dev.local.md (legacy MD: only github_repo is read)
Resolved for current cwd: kiki830621/collaboration_guo_analysis (legacy MD)
```

### `init`

互動式建立 `.claude/issue-driven-dev.local.json`。等同抽出 `idd-issue` Step 0.5.E (fork-aware detection)。

```bash
/idd-config init
```

#### Steps

```
TaskCreate(name="init_check_existing", description="若 .claude/.idd/local.json（或 legacy .claude/issue-driven-dev.local.json）已存在 → AskUserQuestion 確認覆蓋")
TaskCreate(name="init_detect_origin", description="git remote get-url origin → 取 owner/repo")
TaskCreate(name="init_check_fork", description="gh repo view --json isFork,parent,viewerPermission → fork + third-party 偵測(#192)；印 Init stopped: 就停下(#960)")
TaskCreate(name="init_ask_target", description="AskUserQuestion: fork → Upstream/Own fork/Both;third-party → Upstream/tracking repo/local-only(順序 E2 fork → E-TP → E1)")
TaskCreate(name="init_say_if_kept", description="只在雲端 session：寫檔之前先說設定會不會留下；印 write=no 就不寫檔(#960)")
TaskCreate(name="init_write_config", description="寫新路徑 .claude/.idd/local.json（#195；mkdir -p .claude/.idd 先）")
TaskCreate(name="init_show_result", description="show 一次驗收")
```

#### Algorithm（與 idd-issue Step 0.5.E 等價）

**1. 偵測**，照原文執行：

```bash
. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/cloud-gh.sh"      # 雲端 session 裡 gh repo view 改走 REST（#960）；本機不變
ORIGIN=''                                              # 沒有 remote、使用者給了 owner/repo 時填在這裡
[ -n "$ORIGIN" ] || ORIGIN=$(git remote get-url origin 2>/dev/null | sed -E 's#/+$##; s#\.git$##; s#.*[:/]([^/]+/[^/]+)$#\1#')
[ -n "$ORIGIN" ] || { echo "No git remote found at $PWD."; exit 1; }
# 不是單純的 OWNER/REPO 就停，也不印它：remote 的網址裡可能有憑證（#960）
[[ "$ORIGIN" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*/[A-Za-z0-9._-]+$ ]] || { echo "Init stopped: 讀不出 OWNER/REPO（origin 的網址不印，裡面可能有憑證）。沒有寫任何檔案"; exit 1; }

REPO_JSON=$(gh repo view "$ORIGIN" --json isFork,parent,viewerPermission 2>/dev/null)
if [ -z "$REPO_JSON" ] && idd_is_cloud_session; then   # 查不到就說查不到，不當成別人的 repo（#960）
  gh repo view "$ORIGIN" --json isFork > /dev/null     # 原因印在 stderr
  echo "Init stopped: 這個雲端 session 讀不到 ${ORIGIN}，所以不知道它是不是 fork、你有沒有寫入權。沒有寫任何檔案。先把這個 repo 接到 session，再跑一次 /idd-config init"
  exit 1
fi
IS_FORK=$(printf '%s\n' "$REPO_JSON" | jq -r '.isFork')
UPSTREAM=$(printf '%s\n' "$REPO_JSON" | jq -r '.parent.nameWithOwner // empty')

# third-party clone 偵測(hybrid,#192;同 idd-issue Step 0.5.E)
ORIGIN_OWNER="${ORIGIN%%/*}"
SELF_LOGIN=$(gh api user --jq .login 2>/dev/null)
IS_THIRD_PARTY=false
if { [ -n "$SELF_LOGIN" ] || idd_is_cloud_session; } && [ "$ORIGIN_OWNER" != "$SELF_LOGIN" ]; then
  VPERM=$(printf '%s\n' "$REPO_JSON" | jq -r '.viewerPermission // empty')
  case "$VPERM" in
    WRITE|MAINTAIN|ADMIN) IS_THIRD_PARTY=false ;;
    READ|TRIAGE)          IS_THIRD_PARTY=true  ;;
    *)                    if idd_is_cloud_session; then
                            echo "Init stopped: GitHub 沒有說你對 $ORIGIN 的權限，所以不知道它是不是別人的 repo。沒有寫任何檔案"
                            exit 1
                          fi
                          IS_THIRD_PARTY=true        # 空 / NONE / probe 失敗 → fail-safe，且明示提示
                          echo "ℹ third-party detection: push-permission probe unavailable for $ORIGIN (viewerPermission='$VPERM') — applying conservative third-party default." >&2 ;;
  esac
fi
echo "ORIGIN=$ORIGIN IS_FORK=$IS_FORK UPSTREAM=$UPSTREAM IS_THIRD_PARTY=$IS_THIRD_PARTY"
```

- 印 `Init stopped:`：把那一行與 stderr 的原因轉告使用者，**停下**。不問 target，不跑下面任何一個區塊。說的是「讀不出 OWNER/REPO」時，使用者可以自己給 `owner/repo`，填進 `ORIGIN=''` 再跑一次；不要把 origin 的網址印出來。
- 印 `No git remote found`：用 AskUserQuestion 問 `Manually specify owner/repo?`（`Enter owner/repo`／`Cancel`）。使用者給了就填進 `ORIGIN=''` 再跑一次。

**2. 決定 target**，用上一步印出的值：

```text
# 解析順序(同 Step 0.5.E):E2 fork → E-TP third-party → E1 own
TRACKING_UPSTREAM=""; PR_POLICY_OUT=""
if [ "$IS_FORK" = "true" ] && [ -n "$UPSTREAM" ]; then
  # E2: fork → AskUserQuestion three-option
  AskUserQuestion(
    question="$ORIGIN is a fork of $UPSTREAM. Where do new issues go by default?",
    options=[
      "Upstream ($UPSTREAM)",                # bug reports / contributions
      "Own fork ($ORIGIN)",                  # personal TODOs / customization
      "Both — primary upstream + tracking origin"  # ad-hoc group
    ]
  )
  case "$choice":
    "Upstream":   TARGET="$UPSTREAM"; TRACKING_UPSTREAM="$UPSTREAM"
    "Own fork":   TARGET="$ORIGIN";   TRACKING_UPSTREAM="$UPSTREAM"
    "Both":       TARGET="$UPSTREAM"; TRACKING_UPSTREAM="$ORIGIN"
                  # writes a group entry instead — see below
elif [ "$IS_THIRD_PARTY" = "true" ]; then
  # E-TP: third-party clone(無 push 權,#192)→ 三選項,預設不污染對方 repo
  AskUserQuestion(
    question="$ORIGIN looks like a third-party clone (not yours, no push access). Where do issues go?",
    options=[
      "Upstream ($ORIGIN) — ⚠ public, visible to the author",
      "Your own tracking repo (enter owner/repo) — not auto-created",
      "Local-only — no GitHub issues"
    ]
  )
  case "$choice":
    "Upstream":            TARGET="$ORIGIN"
    "Your tracking repo":  TARGET="<entered owner/repo>"
    "Local-only":          TARGET=""        # 不寫 github_repo;提示 GitHub-backed idd-* 暫不可用
  PR_POLICY_OUT="never"                      # 無 push 權 → local direct-commit
  # third-party 寫法見下方 "third-party 額外寫入"
else
  # E1: 你自己的 repo / 你能寫的 org repo → 直接用 origin
  TARGET="$ORIGIN"
fi
```

**3. 寫檔之前：設定會不會留下**（只在雲端 session，#960）。container 會隨 session 消失，沒有進 git 的設定檔也跟著不見。選定 target 之後、寫檔（包括 E-TP 與 Both 的寫法）之前跑這個區塊，把它印的話先告訴使用者。選 Local-only 時不寫檔，也不跑這個區塊。本機只印 `write=yes`。

```bash
TARGET='<OWNER/REPO>'; TRACKING_UPSTREAM=''; PR_POLICY_OUT=''   # 第 2 步的值；沒有就留空
. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/cloud-session.sh"
if ! idd_is_cloud_session; then echo "write=yes"; exit 0; fi
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" repo="$TARGET" || exit 1
FIND="${CLAUDE_PLUGIN_ROOT}/scripts/find-idd-config.sh"
bash "$FIND" path > /dev/null 2>&1; HAS_JSON=$?                   # 1：沒有設定檔
bash "$FIND" repo --configured > /dev/null 2>&1; HAS_REPO=$?      # 1：也沒有舊的 .md 指定 repo
if [ -z "$TRACKING_UPSTREAM$PR_POLICY_OUT" ] && [ "$HAS_JSON $HAS_REPO" = "1 1" ] && [ "$(bash "$FIND" repo 2>/dev/null)" = "$TARGET" ]; then
  echo "write=no"
  echo "不必建設定檔：target 就是 origin（${TARGET}），沒有設定檔時 IDD 本來就用 origin。"
elif [ "$PR_POLICY_OUT" = never ]; then
  echo "write=yes"
  echo "這是別人的 repo：設定只寫在這個 container 裡，不要 commit。session 結束後它就不見了，下一個 container 要再跑一次 /idd-config init。"
else
  echo "write=yes"
  echo "設定檔要 commit 並 push 才會帶到下一個 container；idd-config 不替你 commit。"
  echo "要 commit 的話，寫完先把它移到舊路徑：mv .claude/.idd/local.json .claude/issue-driven-dev.local.json。新路徑的檔案進了 git，idd-ci-gate.sh 會以結束碼 4 停下，/idd-all 也跟著停；舊路徑照樣讀得到。"
  echo "commit 之前跑 git check-ignore .claude/issue-driven-dev.local.json：印出這個路徑就是被忽略了，git add 不會加它，先拿掉那條規則（加 -v 會說是哪一條）。"
  echo "不要 commit 的欄位：ci、verify_forbidden、verify_copy、project_tests.test_command（只從沒有進 git 的 .claude/.idd/local.json 讀；後三個寫在 commit 的檔案裡，/idd-verify 與跑測試都會停下）、collaborators[].email（個資）。"
  [ -z "$TRACKING_UPSTREAM" ] || echo "這是 fork：設定檔只 commit 在你自己的 fork，不要放進會送到上游的 branch（那些 branch 從上游的預設 branch 開）。"
fi
```

- `write=no`：**不寫檔**，直接跑 `init_show_result`。使用者還要別的欄位（例如 `candidates`、`pr_policy`）時才建檔，建檔前把 `write=yes` 那幾件事說一次。
- `write=yes`：說完再寫檔。

**4. 寫檔**。E-TP、Local-only 與 Both 不用這個區塊，見下面兩節。雲端 session 在第 3 步印 `write=no` 時不跑。

```bash
TARGET='<OWNER/REPO>'; TRACKING_UPSTREAM=''            # 上一步的值；TRACKING_UPSTREAM 沒有就留空
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" repo="$TARGET" || exit 1
# #195: write the new path .claude/.idd/local.json (matches config-protocol;
# legacy issue-driven-dev.local.json still resolves via walk-up fallback).
mkdir -p .claude/.idd
cat > .claude/.idd/local.json <<EOF
{
  "github_repo": "$TARGET",
  "github_owner": "$(printf '%s\n' "$TARGET" | cut -d/ -f1)",
  "attachments_release": "attachments"$([ -n "$TRACKING_UPSTREAM" ] && echo ",
  \"tracking_upstream\": \"$TRACKING_UPSTREAM\"")
}
EOF
```

#### E-TP（third-party clone）額外寫入（#192）

若走 E-TP 分支且選了 target（非 Local-only），**不**用上面的 cat block，改用 third-party 寫法（同 `idd-issue` Step 0.5.E F 段）：

1. config 寫到**新路徑** `.claude/.idd/local.json`，含 `"pr_policy": "never"`：

```bash
TARGET='<OWNER/REPO>'                                  # 第 2 步選的 target
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" repo="$TARGET" || exit 1
mkdir -p .claude/.idd
cat > .claude/.idd/local.json <<EOF
{
  "github_repo": "$TARGET",
  "github_owner": "$(printf '%s\n' "$TARGET" | cut -d/ -f1)",
  "attachments_release": "attachments",
  "pr_policy": "never"
}
EOF
```

2. 用共用 helper 把 IDD config 寫進 `.git/info/exclude`（per-clone、不 commit/push、不動對方 `.gitignore`）：

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/git-ignore-block.sh" \
  --target "$(git rev-parse --git-path info/exclude)" \
  --marker "IDD third-party clone config (#192)" \
  --direction exclude \
  ".claude/.idd/" ".claude/issue-driven-dev.local.json" ".claude/issue-driven-dev.local.md"
```

target 用 `git rev-parse --git-path info/exclude`：在 linked worktree 裡它指向所有 worktree 共用的 `info/exclude`（git 實際會讀的那一份）；`--git-dir` 拼出來的 `.git/worktrees/<name>/info/exclude` git 不讀（#446）。

Local-only（`TARGET=""`）：不寫 `github_repo`，提示 GitHub-backed idd-* 暫不可用。

#### "Both" 模式特殊處理

若使用者選 Both，寫 ad-hoc group：

```jsonc
{
  "github_repo": "$UPSTREAM",      // primary
  "github_owner": "...",
  "tracking_upstream": "$ORIGIN",
  "attachments_release": "attachments",
  "groups": [
    {
      "label": "fork-cross-link",
      "repos": [
        { "github_repo": "$UPSTREAM", "role": "primary" },
        { "github_repo": "$ORIGIN", "role": "tracking" }
      ]
    }
  ]
}
```

### `validate`

讀 IDD config（新路徑 `.claude/.idd/local.json` 優先,legacy `.claude/issue-driven-dev.local.json` 次之,#195），schema 檢查。

```bash
/idd-config validate
```

#### Steps

```
TaskCreate(name="validate_load", description="讀 IDD config（.claude/.idd/local.json 優先,legacy 次之,#195），JSON parse")
TaskCreate(name="validate_schema", description="檢查 required fields + 各 candidates/groups 結構")
TaskCreate(name="validate_collaborators", description="若有 collaborators[]：github_login 必填+格式、display_name 必填、role enum、aliases 全域唯一；email 出現→PII warning（#86）")
TaskCreate(name="validate_repo_exists", description="跑〈查 repo 存不存在〉的區塊：github_repo / tracking_upstream / candidates[].github_repo / groups[].repos[].github_repo")
TaskCreate(name="validate_predicate_form", description="when 區塊 path_contains / title_matches 等 key 是 known set")
TaskCreate(name="validate_report", description="輸出 PASS / list of issues")
```

#### Schema check rules

- **required**: `github_repo`（除非有 `groups[]` 含 primary）
- `github_repo` 形式：`owner/repo`（regex `^[\w\-\.]+/[\w\-\.]+$`）
- `candidates[].github_repo` 同上
- `attachments_mode`（若有，頂層或 `candidates[]` 內）：只能是 `release` 或 `local`，其餘 → error（`scripts/attach-upload.py` 讀到別的值會停下，不上傳也不留檔，#420）。只在這兩個地方有效：寫在別處（例如 `groups[]`）、鍵拼成 `attachment_mode`、`attachments-mode`、`attachmentsMode`、`no_upload` 之類，或這份設定頂層沒有這個鍵而順位較低的設定檔（`issue-driven-dev.local.json`、`.local.md`）有寫 → error，script 同樣會停下
- `groups[]` 必須有**剛好一個** `role: "primary"`
- `collaborators[]`（若存在，schema 見 [config-protocol.md](../../references/config-protocol.md)「`collaborators[]` field」）：每個 entry `github_login` **必填**且符合 GitHub login charset `^[A-Za-z0-9-]+$`（明顯錯字如含空白/`@`/中文 → error）；`display_name` **必填**非空；`role`（若有）∈ `{maintainer, collaborator, advisor, external}`（其餘 → warning）；**`aliases` 全域唯一** —— 跨所有 entry 的 `aliases` + `github_login` 攤平後不得重複（否則 fuzzy match 會 ambiguous，這是 error）
- `collaborators[].email` 若出現 → **PII 提醒**（warning，非 error）：email 是可識別個資，不該進 committed/public config，只放 private/gitignored config layer（見 config-protocol.md「PII boundary」）
- `when.path_contains` / `path_matches` / `title_matches` / `label_in` / `git_remote_matches` / `git_branch_matches` / `all` / `any` / `not` — 不認識的 key → warning（不 fail）
- `gh repo view` 對每個 repo 跑（warning 而非 error，因為 private repo 無權限會失敗但 config 本身可能合法）。雲端 session 裡沒有接上的 repo 沒有檢查，照區塊印的 `ℹ` 那一行說，不算 warning（#960）

#### 查 repo 存不存在

```bash
. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/cloud-gh.sh"      # 雲端 session 裡 gh repo view 改走 REST（#960）；本機不變
FIND="${CLAUDE_PLUGIN_ROOT}/scripts/find-idd-config.sh"
CONFIG_PATH=$(bash "$FIND" path); RC=$?
[ "$RC" -le 1 ] || exit "$RC"
if [ "$RC" = 0 ]; then
  REPOS=$(jq -r '[.github_repo, .tracking_upstream, (.candidates[]?.github_repo?), (.groups[]?.repos[]?.github_repo?)]
    | map(strings | select(test("^[A-Za-z0-9_.][A-Za-z0-9_.-]*/[A-Za-z0-9_.-]+$"))) | unique | .[]' "$CONFIG_PATH") || exit 1
else                                                   # 沒有 JSON：只剩舊的 .md，或什麼都沒有
  REPOS=$(bash "$FIND" repo --configured); RC=$?
  [ "$RC" != 1 ] || echo "config=none"                 # 沒有設定檔：沒有東西可以檢查
  [ "$RC" = 0 ] || exit "$RC"
  echo "config=$(bash "$FIND" repo --configured --source 2>/dev/null)（舊的 .md，只有 github_repo 會被讀）"
  REPOS=$(printf '%s\n' "$REPOS" | grep -E '^[A-Za-z0-9_.][A-Za-z0-9_.-]*/[A-Za-z0-9_.-]+$')
fi
printf '%s\n' "$REPOS" | while IFS= read -r R; do
  [ -n "$R" ] || continue
  if WHY=$(gh repo view "$R" --json nameWithOwner 2>&1 > /dev/null < /dev/null); then
    echo "✓ $R (exists)"
  else
    case "$WHY" in
      *"hint: this cloud session cannot reach"*) echo "ℹ ${R}：這個雲端 session 看不到，沒有檢查" ;;
      *) echo "⚠ ${R}：$(printf '%s\n' "$WHY" | head -n 1)" ;;
    esac
  fi
done
```

#### Output

```
✓ JSON valid
✓ github_repo: kiki830621/collaboration_guo_analysis (exists)
✓ tracking_upstream: PsychQuant/macdoc (exists)
⚠ candidates[0].when has unknown key 'directory_contains' (did you mean 'path_contains'?)
✓ groups: 1 group, 1 primary, 1 tracking
PASS (1 warning)
```

### `which`

dry-run target resolution at current cwd — 顯示「如果現在跑 `/idd-issue` 會 route 到哪」。可帶 mock title / labels 模擬 content predicate。

```bash
/idd-config which
/idd-config which --title "fix MCP tool error"
/idd-config which --title "..." --label bug,P0
```

#### Steps

```
TaskCreate(name="which_load_config", description="跑〈設定檔與 target〉的區塊；沒有 JSON 設定檔時 target 與來源照它印的")
TaskCreate(name="which_phase05", description="跑 path-class predicates → tentative_default")
TaskCreate(name="which_phase25", description="若有 --title/--labels → 跑 content predicates → final match")
TaskCreate(name="which_print", description="顯示 step-by-step resolution trace")
```

#### Output

```
=== Resolution trace (cwd: /Users/che/Library/.../teaching/2025/0821 guo) ===

Phase 0.5 (path/git predicates):
  candidates[0] "Music workspace" when.path_contains="creative/music" → MISS
  candidates[1] "Plugin marketplace" when.title_matches="..." → SKIP (Phase 0.5 doesn't evaluate content)
  → tentative_default: kiki830621/collaboration_guo_analysis (config.github_repo fallback)

Phase 2.5 (content predicates, with --title="fix MCP tool error" --label="bug"):
  candidates[1] "Plugin marketplace" when.title_matches="(?i)\\b(plugin|mcp|skill)\\b" → MATCH (mcp)
  → would prompt: "switch from collaboration_guo_analysis to PsychQuant/psychquant-claude-plugins?"

Final (assuming user picks default): kiki830621/collaboration_guo_analysis
Final (if user accepts switch): PsychQuant/psychquant-claude-plugins
```

## Cross-skill 影響（informational, this skill 不動）

`idd-issue` Step 0.5.E 邏輯仍保留以維持 backward compat，但 SKILL.md 應加一句「也可預先用 `/idd-config init` 建好」。等所有 idd-* skills 都引用統一 helper 後，可在 v3.0 把 fork-detection 從 idd-issue 抽掉。

## 不做的事

- **不開 issue**：不論 subcommand 都不呼叫 `gh issue create`
- **不改 GitHub state**：純 local config 操作（`gh repo view` 只是 read 驗證）
- **不寫 `~/.claude/`**：global config 在 config-protocol 還沒設計好，先不做
- **不替你 commit 設定檔**：要不要進 git 由 user 決定。通常不進 git；只有要帶到下一個雲端 container 時，才 commit `.claude/issue-driven-dev.local.json`（`init` 第 3 步，#960）

## 與其他 IDD skills 的關係

| | `idd-config` | `idd-issue` | `idd-list` |
|---|---|---|---|
| 創 issue | ✗ | ✓ | ✗ |
| 讀 config | ✓ | ✓（內嵌） | ✓（內嵌） |
| 寫 config | ✓ init | ✓ E1/E2 fallback | ✗ |
| 解析 target | show / which | Step 0.5 + 2.5 | Step 0.5（path-only） |
| 改 GH state | ✗ | ✓ | ✗ |

## Next Step

設好之後接 `/idd-issue` 開第一個 issue：

```bash
/idd-config init
/idd-config validate
/idd-issue ...
```
