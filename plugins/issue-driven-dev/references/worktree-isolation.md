# Worktree Isolation — Parallel IDD via git worktree

> **Applies to**: `idd-implement`, `idd-verify`, `idd-close`（透過 `--cwd`）+ helper `scripts/idd-worktree.sh`（v1）
> **Purpose**: 讓 N 個 Claude Code window 對同一個 repo 各自跑一條完整 IDD pipeline，互不踩到 working tree / branch HEAD / `.claude/.idd/` staging。
> **Issue**: PsychQuant/issue-driven-development#167

> **先看這裡（#839）**：#480 起，repo 留規格而且帳號有寫入權時，spec preflight 在 git 的 linked worktree 裡回 `linked-worktree` 並停下。要替一張 issue 準備自己的資料夾，用獨立 clone（`idd-clone.py create`，§ Standalone clone）。本文前半的 `idd-worktree.sh`（v1）只適用 § Linked worktree 還適用於哪些工作 列的三種情形。

## Purpose & Layout

IDD skills 假設只有一個 serial executor 在動 git/filesystem state。同時跑兩條 pipeline 會在三個地方對撞：共享的 **working tree**、共享的 **branch HEAD**、以及 repo 相對的 **`.claude/.idd/` staging** 目錄。

關鍵洞察：**一個 git worktree 同時解掉這三個碰撞。** 因為 worktree 有自己獨立的 working directory，而 `.claude/.idd/` 是 repo 相對路徑，所以每個 worktree 自動拿到自己的 working tree、自己 check out 的 branch、自己的 `.claude/.idd/`。一個 isolation primitive 蓋掉全部三層 —— 不需要新的 isolation 機制，只需要一個**約定 + 一個薄 helper**。

**Layout**：

```
<repo-root>/
  .claude/
    worktrees/              ← gitignored（marker-guarded append）
      idd-12/               ← worktree on branch idd/12-<slug>
        .claude/.idd/       ← 這個 worktree 私有的 staging（自動隔離）
      idd-34/               ← worktree on branch idd/34-<slug>
        .claude/.idd/
```

- **Worktree path**：`.claude/worktrees/idd-<N>/`，落在 repo root 底下（與 harness `EnterWorktree` 的位置一致）。
- **Branch**：helper 在建 worktree 時就把 feature branch `idd/<N>-<slug>` 一起建出來（`git worktree add -b idd/<N>-<slug> <path> <default-base>`）。
- **Gitignore**：`.claude/worktrees/` 會被冪等地（marker 註解守衛）透過既有 `git-ignore-block.sh` 加進 common Git directory 的 `info/exclude`（linked worktree 共用）；不改 tracked `.gitignore`，這樣 worktree 目錄不會在主 working tree 裡顯示成 untracked。

## Linked worktree 還適用於哪些工作（#839）

spec preflight（`spec-change.py preflight`）依序判斷：帳號沒有寫入權，回 `third-party`；repo 的擁有者不留規格，回 `declined`；兩者都不是、而且所在的資料夾是 linked worktree，回 `linked-worktree` 並停下。Spectra 在 linked worktree 裡會把檔案寫進主工作樹，`spec-change.py init` 也因此拒絕。所以 `idd-worktree.sh` 開的 linked worktree 只適用下面三種工作。這是封閉列舉，不得依性質相似類推：

1. 帳號對這個 repo 沒有寫入權（preflight 回 `third-party`，不寫規格）。
2. repo 的 IDD 設定寫了 `"spec": "none"`（擁有者不留規格，preflight 回 `declined`）。
3. 不經過 `idd-implement`、`idd-plan`、`idd-all`、`idd-all-chain` 的工作：人自己在一個 branch 上改東西，或只是要另一份工作樹來看、來比對。這些不跑 spec preflight。

其他情形（repo 留規格、帳號有寫入權，而且要跑上面四個 skill 之一）需要自己的資料夾時，用獨立 clone：`python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" create <N> --repo-root <dir>`，把印出的路徑交給 `--cwd`（§ Standalone clone）。在 linked worktree 裡照跑會停在 preflight；停下時還沒有建立任何東西。

Spectra 修正 linked worktree 的行為之後，這一節可以收回；目前沒有時間表。

## Helper Workflow

Helper 是一支 bash script，不是 skill（D3：與既有 extracted-helper 慣例一致，~30% 獨特 surface 不值得開第 15 個 skill）。位置：

```
plugins/issue-driven-dev/scripts/idd-worktree.sh
```

三個 subcommand：

### `create <N> [--slug <s>] [--repo-root <path>]`

建 `.claude/worktrees/idd-<N>/`，check out 在 branch `idd/<N>-<slug>`，確保 `.claude/worktrees/` 已 gitignored，然後**把 worktree 的絕對路徑印到 stdout（且只印這個）** —— 這個值就是要餵給 `--cwd` 的東西。所有診斷訊息走 stderr，stdout 保持可被 caller / `--cwd` 直接 parse。

- **Slug 來源**（高到低）：`--slug` flag → gh issue title slugified（lowercase、non-alnum runs → `-`、capped 40 chars，由 `scripts/lib/branchname.py` 算）→ 無 title source，或標題沒有英文字母與數字時 bare `idd/<N>`。給了 `--slug` 而內容是空白時 exit 2，什麼都不建（#935）。
- **Idempotent**：對已存在的 `<N>` 再跑一次 → 印既有路徑、exit 0，不會建第二個 worktree。
- **Submodule**（#461）：worktree 裡有 `.gitmodules` 時，沒有內容的 submodule 會以 `git submodule update --init --recursive` 初始化（可能要連網；不跳密碼提示），已經有內容的不動。失敗時 exit 6、stdout 沒有路徑，這次建的 worktree 與 branch 會收回；原本就在的 worktree 與 branch 保留。設成 `update=none` 而被 git 跳過的 submodule 不算失敗，stderr 會列出來。
- **Base branch**：預設從 `origin/HEAD` 的 target，否則本地 `main`/`master`，否則當前 HEAD。

```bash
# 典型用法：拿印出的路徑去開 pipeline
WT=$(bash plugins/issue-driven-dev/scripts/idd-worktree.sh create 42)
echo "$WT"   # → /abs/path/to/repo/.claude/worktrees/idd-42
```

### `cleanup <N> [--force] [--repo-root <path>]`

移除 `.claude/worktrees/idd-<N>/`。

- 不存在 → exit 0（idempotent no-op），並在 stderr 印一行 `note: no worktree registered at … — nothing removed.`；若有名稱像這個 issue、但不是 `idd-<N>` 的 worktree（例如 harness 建的 `idd-<N>-<slug>`），一併列出，**不移除**（#323：exit 0 本身分不出「清掉了」與「沒東西可清」）。
- 有 uncommitted changes 且未給 `--force` → **拒絕**、exit 5、worktree 保持原狀、stderr 指出哪個 worktree 是 dirty。
- worktree 裡有另一個可能有自己東西的 git repository、且未給 `--force`（#880）→ **留著不刪**、exit 7，stderr 列出每一個的路徑與原因。`idd-clone.py create --dir` 放進去的 clone 就是一種。它在被忽略的資料夾裡，`git status` 看不到，而它有自己的 git 目錄，會跟著 worktree 一起消失。這是直接看磁碟，不靠記錄，所以 worktree 搬過也找得到。哪些不算，見 § 資料夾裡的其他 git repository。clone 先用 `idd-clone.py cleanup` 清掉。
- worktree 裡有初始化過的 submodule、且未給 `--force`（#461）→ **留著不刪**、exit 7，stderr 一行說明路徑與清除指令。submodule 的 repository 會跟著 worktree 一起消失，裡面的 commit 是不是別處也有，無法可靠判斷，所以由人確認後加 `--force`。這不是失敗，`idd-close` 照常結案。
- worktree 的 `.claude/.idd/attachments/` 底下（子目錄裡的也算）有 git 沒有追蹤的檔案、且未給 `--force`（#420）→ **留著不刪**、exit 8，stderr 列出那些檔案與清除指令。只存本機的附件被 git 忽略，`git status` 與 `git worktree remove` 都不會說，而這裡可能是唯一一份。重新下載得到的附件也算在內，因為這裡分不出來。這不是失敗，`idd-close` 照常結案。exit 5 與 7 的訊息也會列出這些檔案，因為它們也教人用 `--force`。
- 給 `--force` → 不管有沒有 uncommitted changes、submodule 或附件都移除。
- **Branch 永遠保留**（關聯的 PR 可能還開著或已 merge，與 worktree 生命週期解耦）。

### `list [--repo-root <path>]`

每個 IDD worktree 印一行：`<N>\t<branch>\t<path>`（tab 分隔）。沒有任何 IDD worktree 時印空、exit 0。用來巡 orphan（`idd-close` 沒跑到、issue 被放棄留下的 worktree）。

### Exit Codes

| Code | 意義 |
|------|------|
| `0` | success（含 idempotent re-create / cleanup no-op；cleanup no-op 會在 stderr 印 `note:`，#323）|
| `1` | generic error |
| `2` | usage error（壞 subcommand / N 非正整數或缺漏 / `--slug` 是空白）|
| `3` | target 不是 git repository（訊息會指名 `--repo-root`）|
| `4` | branch-name conflict（`idd/<N>` 或 `idd/<N>-*` 已 check out 在**另一個** worktree/path 上）|
| `5` | refuse-dirty（cleanup 被 uncommitted changes 擋住、未給 `--force`）|
| `6` | create：submodule 初始化失敗（#461）；stdout 沒有路徑 |
| `7` | cleanup：worktree 裡有 submodule（#461）或另一個可能有自己東西的 git repository（#880，例如一張 issue 的 clone），留著不刪；未給 `--force` |
| `8` | cleanup：worktree 裡有 git 沒有追蹤的附件，留著不刪（#420）；未給 `--force` |

### Env

| Var | 效果 |
|-----|------|
| `IDD_WORKTREE_NO_GH=1` | 跳過 gh-title slug 推導（offline / hermetic 環境）。slug 退回 bare `idd/<N>`，除非有給 `--slug`。|

## Case B Usage Pattern（multi-window）

Case B = N 個獨立的 Claude Code window，各自對同一 repo 跑一條完整 pipeline。**人 / orchestrator 負責開 window 並呼叫 helper**；IDD 不決定「何時該平行」。

> 下面的流程只在 § Linked worktree 還適用於哪些工作 列的三種情形走得完。其他情形把第 1 步換成 `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" create 42 --repo-root <dir>`，其餘相同（`--cwd` 給印出的路徑）；那個 clone 由 `idd-close` 清（§ 清掉 clone）。

在一個**新開的 Claude Code window** 裡：

```bash
# 1. 建 worktree，拿印出的絕對路徑
bash plugins/issue-driven-dev/scripts/idd-worktree.sh create 42
# stdout → /Users/che/Developer/myrepo/.claude/worktrees/idd-42
```

```text
# 2. 把那個路徑餵給整條 pipeline 的 --cwd（這裡用 /Users/.../idd-42 代表它）
/idd-implement #42 --cwd /Users/che/Developer/myrepo/.claude/worktrees/idd-42
/idd-verify    #42 --cwd /Users/che/Developer/myrepo/.claude/worktrees/idd-42
/idd-close     #42      # ← 自動 GC 這個 worktree
```

同時，**另一個 window** 對 `#43` 跑一模一樣的流程（`create 43` → `--cwd .../idd-43`），兩條 pipeline 因為各自有 working tree / branch / `.claude/.idd/` 而互不干擾。

`idd-implement` 透過 **Phase 0.5 worktree-branch acceptance clause** 接住這個流程：當 `git branch --show-current` 命中 `idd/<N>` 或 `idd/<N>-*`（正在被 implement 的 issue 號），就把它當成 feature branch、跳過「必須從 default branch 起步」的 precondition。acceptance 是 **slug-agnostic** 的（`idd/<N>-` 後面接什麼 slug 都算），所以 helper 建的 slug 和人預期的不一致也沒關係。

`idd-close #N` 完成 close 後會呼叫 `idd-worktree.sh cleanup <N>` 自動 GC：clean tree → worktree 消失；dirty tree → 印一行 warning、worktree 留著等手動處理；有 submodule 或沒有進 git 的附件 → worktree 留著，helper 說明原因。GC 是 **best-effort** —— helper 不存在（舊版 plugin）或 cleanup 拒絕，`idd-close` 只 surface warning，**永遠不擋 / 不 fail close**。

## Convergence Model

**N parallel issues → N independent branches → N PRs。沒有 merge-back。**（D1）

每條平行 IDD 產出自己的 feature branch 和自己的 PR（一個 issue 一個）。v1 **不**把 N 個 worktree branch 併成一個 cluster PR。

這裡有一個必須講白的張力：**single-clustered-PR 和 parallelism 是相反的 convergence model。**

| 想要的結果 | 用什麼 | Convergence |
|-----------|--------|-------------|
| N 個獨立 issue、各自一個 PR、平行跑 | **worktree isolation（本 doc）** | N branches → N PRs（fan-out）|
| 一組相關改動、整鏈收進**一個** review PR | **sequential `/idd-all-chain`** | root + emergent spawn → 1 cluster branch → 1 PR（fan-in）|

IDD 已經擁有 sequential 的 single-PR 那一側（`/idd-all-chain` Phase 2 是在**一條** cluster branch 上的 pop-invoke-enqueue loop）。追求 parallel-into-one-PR 會重蹈那套機制、再多加一個 worktree-branch merge-back + 衝突解決步驟。走 N-PRs 這條直接刪掉整個問題。**需要一個 clustered PR 的工作，請用既有的 sequential `/idd-all-chain`，不要用 worktree isolation。**

## Shared-State Parallel Safety

v1 **不加任何新的 locking layer**。平行安全靠三件已存在的事撐住（D7）：

1. **Per-worktree working dirs** — 每個 worktree 有自己的 `.claude/.idd/`，attachment staging / run-log path / 任何 repo 相對的 `.claude/.idd/` artifact 都自動落在各自的 worktree 目錄裡，不互相覆蓋。
2. **Issue-scoped attachment naming** — attachment upload 命名為 `issue_<N>_*`（issue 範圍）。不同 issue 永遠不撞名；同一 issue 的平行處理是罕見 re-run。
3. **#76-hardened run-log** — `.claude/.idd/issue-runs/<run_id>.jsonl` 已經 collision-hardened（ms-precision run_id + nonce + noclobber），即使在同一個 `.git` 底下也安全。

**已知邊界（documented, not fixed in v1）**：worktree 各自有獨立 index，但共享 `refs` / `packed-refs`。更新**不同** branch ref 的 concurrent commit 通常安全，但高並發極少數情況可能在 `.git` 層的 `index.lock` 上 contend。v1 鎖定**人類節奏的 multi-window 低並發**用途，不是 high-fanout automation。`~/.cache/idd-route/stats.jsonl` 的 append 是 line-oriented 且容忍罕見 interleave。

## Deferred: Case A（within-window agent teams）

> **此區段刻意標明為 DEFERRED。** 以下能力**不在 v1**，記錄於此是為了讓本 doc/contract 成為它未來建構時的**穩定地基**。

**Case A** = 單一 Claude Code window 內、由 orchestrator 叫起平行 **sub-agent**，一群 sub-agent 在**同一個 coherent feature** 上協作，最後必須 **merge 回一個 cluster PR**。

為什麼 defer（D2）：

- 目前**零** IDD code 把 skill 當 parallel sub-agent 叫起 —— Case A 是淨新增的 orchestration entry point。
- Case A 需要 D1 non-goal 裡那套 **merge-back 協定**（N 個 worktree branch 收進一個 cluster PR + 衝突解決），這正是本 doc 刻意刪掉的問題。
- diagnose 標記 Case A 可能 premature：真實使用若以 Case B 為主，先做 Case B 才務實。User 已確認 Case B 是 primary target。

Case A 落地時會用的 harness primitive：**`Agent(isolation:"worktree")`** —— 由 harness 在 spawn sub-agent 時替它開一個隔離 worktree，正好對應本 doc 描述的 `.claude/worktrees/idd-<N>/` 約定。換句話說，Case A 是把本 doc 的 isolation primitive 從「人手動開 window + 跑 helper」升級成「orchestrator 程式化 spawn」，**isolation 契約本身不變** —— 這就是 v1 把它凍結成 reference doc 的意義。

## Tree-lock: asymmetric escalation（v2.85.0+, #183）

上面的 worktree primitive 在 v1 是 **advisory**——「prefer a worktree」靠人記得手動跑 helper。**Tree-lock 把它變成 normative 機制**：`idd-implement` Step 0.4 在 path resolution 之前先跑 `scripts/idd-tree-lock.sh acquire`，由 lock 狀態**自動**決定要不要 escalate 進獨立的 clone（#488 之前是 linked worktree）。這是 #183 discuss（2026-06-03）收斂的 **Option D — lock-based asymmetric escalation**。

| acquire 結果 | 行為 |
|--------------|------|
| **exit 0**（first-come / solo） | 留在 shared main tree、direct-commit、**零 worktree 稅**、慣例不變 |
| **exit 3**（另一 live session 持鎖） | **自己** escalate：`python3 scripts/idd-clone.py create <N> --repo-root <dir>`，在獨立的 clone（`.claude/worktrees/clone-<N>/`）裡工作，見下方 § Standalone clone（#488）。helper 失敗時印它的原因與一行警告，留在 shared tree |
| **exit 4 / 其他**（lock infra 壞） | **fail-open**：留在 main tree + visible warning，**永不**擋工作 |

**PR mode 的 `/idd-all` 在建 branch 之前就要鎖（#842）**：`idd-implement` 才要的話，別的 session 的資料夾已經被換了 branch。Step 0.5 呼叫 `scripts/claim-tree.sh`，別的 session 持有鎖時整個 run 從第一步起就在這張 issue 的 clone 裡，`idd-implement` Step 0.4 隨後拿到的是 clone 的鎖。結束碼見該 script 的開頭。

**`/idd-plan` 遇到開著的 change 時，問人之前也要鎖（#497）**：那個 change 可能是別的 session 正在實作的。別的 session 持有鎖時它以 Aborted 結束，不移進 clone：開著的 change 在這個工作樹裡，clone 裡沒有。`scripts/leftover-change.py` 動手之前自己再要一次。以 Aborted 結束時只還這次拿到的鎖。

**Lock 契約**（`scripts/idd-tree-lock.sh`）：

- Lock = 檔案 `.claude/.idd/tree-lock`（`set -C` atomic），記錄 holder / pid / heartbeat / epoch / pid_start 或 start（pid 的啟動時間：Linux 是 `start=proc:<boot id>:<tick 數>`，其他平台是 `ps` 印的 `pid_start`，#540、#612）；透過 common Git directory 的 `info/exclude` 排除，不改 tracked `.gitignore`。
- **Scope = cross-terminal；anchor = `$PPID`**：lock 記錄的是 **`$PPID`（harness shell，持久跨 instance 的 Bash calls、instance 結束才死）**，不是 helper 自己的 `$$`（subprocess，一返回就死 → 會讓 lock 變 no-op，#183 verify B1）。所以 isolation 對「**分開 terminal / 分開 `claude` instance**」的並行（就是 ai_martech ~3 個並行 session 的真實情境）生效。`$PPID` 唯一分不出的——**同一 instance 內** sub-agent 共用 `$PPID`——正是 already-deferred 的 Case A（見上節），刻意 out of scope。
- **身分由 `--session-of "$PPID"` 決定（#680）**：skill 的 acquire 與 release 都用它。區塊包在自己的 shell 裡跑（`bash <<EOF`、script 檔）時 `$PPID` 是那個 shell，同一個 session 的第二次 acquire 就會被自己的鎖擋下。所以 id 依序取 `IDD_SESSION_ID`、`session-$CLAUDE_CODE_SESSION_ID`、`tree-<pid>`；pid 取還活著的 `$CLAUDE_PID`，沒有才用傳進來的那一個。鎖記的 pid 與啟動時間都跟自己相同時也算自己的（設了 `IDD_SESSION_ID` 時只比 id）。`mine --session-of "$PPID"` 只回答鎖是不是自己的（`0` 是，`1` 不是或沒有鎖），什麼都不改；`/idd-plan` 用它分辨之前就拿著的鎖與這次才拿到的鎖，持有者已經不在而被它接手的也算這次拿到的（#497）。
- **Liveness, never doneness**：acquire 撞到既有 lock 時，用 **PID liveness**（`kill -0` recorded `$PPID`）判定 holder 是否還活著——dead → 自動 reclaim、alive → exit 3。PID 活著但現在的啟動時間與 lock 記的不同，表示 PID 已被別的行程重用 → 當成 stale reclaim（#540）；比的是同一種來源：`start=proc:…` 比 `/proc/<pid>/stat` 第 22 欄與它從哪一次開機算起（`/proc/sys/kernel/random/boot_id`），`pid_start=` 比 `ps -o lstart=`，不同來源不互相比較（#612）。lock 沒有記啟動時間（舊格式）或那個來源現在讀不到時只看 PID，照舊當成 alive。**永不**問「holder 做完沒」。PID 不可驗時（含 atomic-create 的短暫窗）用 heartbeat / mtime-TTL（`IDD_TREE_LOCK_TTL`，預設 1800s）作 backup：fresh lock 視為 held、stale 才 reclaim。
- **Atomicity**：lock 是用 `set -C`（noclobber）原子建立的**檔案**（create + 寫 content 一步到位，無 mkdir-then-write 窗），stale reclaim 先取得 `mkdir` mutex，再檢查 liveness 並重建，避免晚到的 reclaimer 抹掉別人剛拿到的新鎖。
- **Asymmetric**：first-comer 免費持 tree（不預測未來）；later-comer 偵測 lock 自己隔離。沒有 session 會 retroactively 搬 tree。
- **idle ≠ done 被繞過**：later session **不等** holder 結束——它立刻隔離。Lock 只回答「此 tree 還有別的 live session 嗎」，由 liveness 回收，從不由「做完了嗎」回收（這次 ai_martech incident 的 watcher 證明 process-quiet ≠ session-done）。
- **Release**：`idd-close` Step 6.8 釋放（holder-scoped + idempotent）；必須沿用 acquire 的 `--id`，`--pid` 不會選擇 holder。stderr 回報已釋放、原本就空或不同 holder 而保留；刪除失敗回 exit 4。session 異常結束留下的 stale lock 由下一個 `acquire` 自動 reclaim。

**與 #184 的關係**：escalated session 在自己的 clone 裡 commit，放大了 orphan-commit 風險（commit 沒有經由 origin 完整回到 main）。所以 tree-lock 與 **#184 merge-completeness gate** 是配套——lock 防 FM-1（並行碰撞），#184 gate 防 FM-2（orphan）。fail-open 之所以安全，正因 #184 是正確性兜底。

**fixtures**：`scripts/tests/idd-tree-lock/test.sh`（acquire-race-one-winner / dead-PID-reclaim / live-PID-held / fail-open / holder-scoped-release）。

### Standalone clone（#488）

後到的 session 不用 linked worktree：Spectra 在 linked worktree 裡會把檔案寫進主工作樹，spec preflight 在那裡一律回 `linked-worktree` 並停下，要寫規格的 issue 就做不了。`idd-implement` Step 0.4 改呼叫 `scripts/idd-clone.py`，建法與 rest mode 替每張 issue 建資料夾的方式相同（`git clone --reference-if-able <主資料夾> --dissociate` origin 的 URL）。上面 v1 的 `idd-worktree.sh` 仍是人手動開 worktree 的工具，Step 0.4 不再呼叫它。

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" create <N> --repo-root <dir> [--dir <位置>]   # stdout 最後一行是 clone 的路徑
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" in-clone --cwd <dir> [--issue <N>]   # 0：在這種 clone 裡（印主資料夾）；1：不是。帶 --issue：<dir> 要正是 #N 的 clone
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" hooks --cwd <dir>              # push 之前：主資料夾會跑、這裡不會跑的 git hook，一行；沒有就不印（#997）
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" list --repo-root <dir>         # 每個 clone 一行（#836）
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" cleanup <N> --repo-root <dir>  # 都在 origin 上才刪；stdout：removed／kept／absent 加路徑
```

clone 的位置與內容：

- 位置是主資料夾的 `.claude/worktrees/clone-<N>/`（`<dir>` 是 linked worktree 時，取它的主工作樹）。它有自己的 `.git` 目錄，`git worktree list` 不會列出它。`--dir` 可以換位置，見 § 指定 clone 的位置。
- 它在 origin 的預設 branch 上，內容是 origin 現在有的。主資料夾還沒 push 的 commit 不在裡面；clone 裡的 commit 也只會經由 origin（push、PR）回到主資料夾。
- `user.name`、`user.email` 沿用主資料夾的值；`core.hooksPath` 在符合條件時也是，見下面的 **git hook**。clone 自己的 exclude 檔加上 `.claude/.idd/state/`、`.claude/worktrees/`、`.claude/.idd/tree-lock*`、`.claude/.idd/local.json`。
- git 目錄裡有一個 mark（`idd-clone-mark`），記 issue 號與主資料夾，`--dir` 建的還記位置；`in-clone` 讀的就是它。
- submodule（含巢狀的）在交出資料夾之前取出來，不提示密碼；取不出來就以 3 結束、不留 clone（#842）。
- 同一張 issue 再呼叫一次會沿用同一個資料夾，裡面的東西不動。別的 checkout 建的 clone 不沿用，即使 origin 相同，以 `4` 結束（#880）。

**Spectra 的指令一律先 `cd "$CWD"` 再下。** Spectra CLI 沒有目錄選項，讀寫的是 shell 所在的 repo；`spec-change.py` 的子指令吃 `--cwd`，Spectra 不吃。在 clone 以外的目錄下 `spectra new change`、`spectra list`、`spectra archive`，狀態會寫進另一個 repo。

**本機設定檔**。CI 閘門與 `project-test.py` 只從 repo 自己未追蹤的 `.claude/.idd/local.json` 讀指令，新的 clone 沒有這個檔。`create` 把主資料夾那一份整個複製過去（逐位元組，#843），所以在 clone 裡讀到的 `ci`、`project_tests`、`pr_policy`、`verify_stop`、`merged_branch` 與其他欄位都和主資料夾一樣。條件是下面五項都成立。這是封閉列舉，不得依性質相似類推；任何一項不成立就不複製，clone 裡的讀取端照一般新 clone 的方式找設定。

1. 主資料夾的 `.claude`、`.claude/.idd`、`.claude/.idd/local.json` 都不是 symlink、屬於執行的使用者、group 與 others 不可寫。
2. `local.json` 是一般檔案而且 git 沒有追蹤它；兩個資料夾裡沒有 `.git`，也不是 submodule。第 1、2 項由 `scripts/lib/configsource.py` 判定，與 CI 閘門問的是同一份檢查（#841）。
3. 檔案不超過 1 MiB、讀得成 JSON 物件；有 `ci` 的話它是物件。
4. clone 裡的 `.claude`、`.claude/.idd` 是一般資料夾或不存在，`local.json` 沒有被追蹤、也還不存在。
5. git 在 clone 裡會忽略這個路徑（寫入前後各問一次）。repo 自己的 `.gitignore` 可以取消忽略，而且優先於 `.git/info/exclude`，設定就可能跟著改動一起被提交，所以那時不留下副本。

沒有複製過去時，`attachments_mode` 仍然算數：`attach-upload.py` 自己去讀主資料夾同一個位置的設定（#420），子目錄裡的設定也是。

helper 在 stderr 印一行說明結果，開頭只有四種：`config: copied`（後面列出檔案設了哪些最上層欄位，不印任何值）、`config: none`（主資料夾沒有這個檔）、`config: not copied`（附原因）、`config: kept`（沿用的 clone 已經有檔，不覆寫；舊版 helper 寫的只有 `ci` 的檔也一樣，要換成整份就先刪掉 clone 裡那個檔再跑一次 `create`）。

**git hook（#997）**。`git clone` 不複製主資料夾的 `core.hooksPath`（它記在 `.git/config`），也不複製 `.git/hooks` 裡的檔；沒有 hook 時 git 不印任何東西，所以少了 `pre-push` 的 push 看起來和檢查全過一樣。`create` 建新的 clone 時，下面四項都成立才把 `core.hooksPath` 照主資料夾的寫法設進 clone。這是封閉列舉，不得依性質相似類推；任何一項不成立就不設。

1. 主資料夾有這個設定，而 clone 自己還沒有同一個值（全域設定本來就到得了 clone）。
2. 值是工作樹裡某個資料夾的相對路徑：不是工作樹的最上層，不以 `/` 或 `~` 開頭，沒有 `..`，不在 `.git` 裡。
3. 主資料夾的那個資料夾裡，沒有 git 沒追蹤的檔，被忽略的也算。舊版 husky 的 `.husky` 有被追蹤，但 hook 會讀一個被忽略的 `.husky/_/husky.sh`：只帶設定過去，clone 裡的每次 commit 都會失敗。
4. clone 裡的那個資料夾有 git 追蹤的檔，路上沒有 symlink。

`create` 在 stderr 印一行，開頭只有五種：`hooks: carried`（設了；主資料夾有、clone 裡沒有的 hook 另外列出）、`hooks: none`（主資料夾不跑任何 hook）、`hooks: same`（不必設，clone 本來就跑一樣的 hook，例如全域設定或 `init.templateDir` 給的）、`hooks: not run in the clone`（列出 hook、主資料夾從哪裡跑它、為什麼沒帶）、`hooks: kept`（沿用的 clone，跑一樣的 hook）。`.git/hooks` 裡的檔不複製，只說出來。沿用既有的 clone 時不改它的設定；這次更新以前建的 clone 要用主資料夾的 hook，就自己在裡面設一次 `git config core.hooksPath <值>`。

`hooks --cwd <dir>` 在 push 之前問同一件事，也適用 rest mode 的資料夾與 linked worktree：主資料夾會跑的 hook 在 `<dir>` 不會跑，就在 stdout 印一行；分不出來也印一行；其餘不印。它只提示，結束碼是 0（用法錯誤是 2）。`/idd-all` Phase 5、`idd-implement` Step 5.5、`/idd-all-chain` Phase 3 都在 push 之前呼叫它，回報照抄那一行。算不算「會跑」，看的是 git 讀 hook 的那個資料夾裡有沒有同名的可執行檔，而且是同一個 hook（兩邊的設定相同，或檔案內容相同）。git 新版本從設定檔讀的 hook（`hook.<名稱>.command`）不看。

帶過去之後要知道的事：

- clone 裡跑的是目前 branch 自己的 hook 檔，與主資料夾現在的行為相同。需要 `node_modules` 這類沒有被追蹤的檔的 hook，在 clone 裡會失敗並印出自己的訊息。
- `pre-push` 在每一次 push 都跑，不只在 Phase 5：推 tag（手動 `/idd-verify` 的 verified tag）與刪遠端 branch（合併之後的 `delete-branch`）也是 push，各再跑一次。
- rest mode 的資料夾不帶 hook（`user.name` 與 `user.email` 以外都不帶），只有提示。
- `cleanup` 自己下的 git 指令不跑 clone 的 hook。

**`routing-stats.jsonl` 在這種 clone 裡不寫。** `idd-verify` Step 5d 與 `idd-close` Step 4.5 先問 `in-clone`；是的話不呼叫 `idd-route`，印一行 `routing outcome not recorded: this run is in a standalone clone`，verify 報告也寫這一句。這個檔在有些 repo 是被追蹤的，寫進 clone 會弄髒受審的工作樹，不 commit 又會跟著 clone 消失。rest mode 的資料夾沒有這個 mark，照舊（#584）。

**呼叫 `idd-implement` 的流程怎麼跟過去。** `idd-implement` 的最後一行印 `→ worked in: <目錄> (branch <名稱>)`。`/idd-all` 在 Phase 4 之前把那個目錄交給 `close-stage.py handover --cwd <原目錄> --issue <N> --to <目錄>`，之後每一步都在印出的 `cwd` 與 `branch` 上做。目錄沒變就什麼都不動；是這張 issue 的 clone，就把 run-state（時間、旗標、`run_id` 不變，`branch` 改成 clone 所在的 branch）與 unattended 標記搬過去。下列情況以 4 結束、什麼都不動（封閉列舉，不得依性質相似類推）：目錄不是從這個主資料夾替這張 issue 建的 clone；rest run 的 issue；chain 裡的 run；direct-commit 的 run 而 clone 不在原本那個 branch 上，或 PR 的 run 而 clone 不在 `idd/<N>-…` 上；原目錄的 branch 有 commit 既不在 origin 的預設 branch 上、clone 裡也沒有；clone 裡有更早一次 run 留下、可能記著 merge 的結果。

訊息裡的 origin URL 不含帳號與密碼（`ghread.py` 的 `no_userinfo`）。

**結束碼**（封閉列舉）：`0` 完成（`cleanup`：已刪，或那裡本來就沒有 clone）；`1` `in-clone`：不在這種 clone 裡；`2` 用法錯誤；`3` git 做不到（不在工作樹裡、沒有 origin、clone 失敗；`cleanup`：資料夾刪不掉）；`4` 那個位置已經有不是這支 helper 替這張 issue 建的東西，或 `.claude`、`.claude/worktrees` 是 symlink，或這張 issue 的 clone 在別處、或記錄的那一個現在不在，或 `--dir` 的位置不能用（後三項見 § 指定 clone 的位置）；`5` `cleanup`：clone 留著，原因在 stderr。`create` 的 `3` 與 `4` 不會在那個位置留下新東西；`cleanup` 的 `2`、`4`、`5` 什麼都不刪。

#### 指定 clone 的位置（#880）

有些工具替每個代理開一個 linked worktree，並規定它只能動自己的 worktree。在那裡啟動的 `/idd-all`、`/idd-all-chain` 會停在 spec preflight，印出建 clone 的指令與接著用 `--cwd` 重跑的寫法；它自己不建，因為預設的位置在主資料夾裡。不能寫主資料夾時，用 `--dir` 給位置：

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" create <N> --repo-root <worktree> --dir <worktree>/.claude/worktrees/clone-<N>
```

- `--dir` 是 clone 本身的路徑，不是上一層。那裡要還沒有東西，或正是這張 issue 的 clone；上層的資料夾不存在就建起來，clone 沒有建成時再移掉自己建的空資料夾。寫進 clone 的內容（設定檔、作者、exclude、submodule）與預設位置完全相同，設定檔一樣取自主資料夾。
- 位置只收兩種（封閉列舉，不得類推），其他一律以 `4` 結束：(1) 不在任何 git repository 裡的路徑；(2) 這個 repo 的 linked worktree 裡的 `.claude/worktrees/clone-<N>`，那裡的 git 要忽略它，而且那個 worktree 不在一個 clone 裡。放在別的 clone 或 checkout 的忽略資料夾（例如 `build/`）裡的 clone，會跟著外層一起被清掉。
- 主資料夾的工作樹不會多出東西。只有各個 worktree 共用的 git 目錄會寫三樣：`info/exclude` 的那一段、記位置的 `idd-clone-places`、空的鎖檔 `idd-clone-lock`。
- 一張 issue 只有一個 clone。已經有了（不論在哪）而 `--dir` 給的是別處，以 `4` 結束並寫出它在哪裡。之後不帶 `--dir` 的 `create`、`cleanup`、`list` 與 `idd-workdirs.py list` 都照記錄找到它，`close-stage.py handover` 也認得它。兩個 session 同時替同一張 issue 建、位置不同時，先完成的留下，另一個以 `4` 結束並寫出前者在哪裡。
- **記錄的 clone 現在不在那裡時，`create` 以 `4` 停下**，不另外建一個：資料夾可能只是暫時不在（磁碟沒有掛上），或被搬走了，裡面可能有別處沒有的 commit。訊息寫出三條路：把資料夾放回去；搬走了就用 `create <N> --dir <現在的位置>` 接回來；確定沒有了，就執行它印出的 `git config … --remove-section` 忘掉記錄。`cleanup` 這時說出記錄的位置，記錄留著。
- **clone 放在 linked worktree 裡時，刪掉那個 worktree 會連 clone 一起刪掉**，`git worktree remove` 不會先說。clone 裡還沒 push 的 commit 只在那裡。`idd-worktree.sh cleanup` 會留著這樣的 worktree（exit 7）；其他工具不知道它。

#### 清掉 clone（#836）

`idd-close` Step 6.7 在 `idd-worktree.sh cleanup` 之前呼叫 `idd-clone.py cleanup <N>`，best-effort，不擋 close。先清 clone，是因為它可以在那個 worktree 裡，而裡面有 clone 的 worktree 會留著（#880）。clone 有自己的 git 目錄，刪掉就拿不回來，所以只有下面六項**全部**成立才刪。這是封閉列舉，不得依性質相似類推；任何一項不成立、或讀不出來，就留著，並在 stderr 逐條印出原因。沒有 `--force`。

1. 位置是主資料夾的 `.claude/worktrees/clone-<N>`，或 `create --dir` 記下、現在還有資料夾的那一個（#880），路上沒有 symlink；它是有自己 git 目錄的資料夾，git 目錄裡的 mark 寫的是這張 issue 與這個主資料夾，origin 與主資料夾相同。不符合時以 `4` 結束：不是這支 helper 建的東西它不判斷、不刪。
2. `--repo-root` 與下指令時所在的目錄都不在這個 clone 裡，而且 cleanup 自己拿到它的 tree lock（`idd-tree-lock.sh acquire`，持有者是 cleanup 這個行程；持有者已經不在的鎖會被收掉），一直拿到刪掉或決定留著為止：這段時間裡要在 clone 裡開始工作的 session 拿不到鎖。還活著的 session 持有、或鎖拿不到，就留著。整條 run 都跑在 clone 裡的 close 因此不會刪自己站著的資料夾：Step 6.8 與之後的回報還要用它，要之後從主資料夾再下一次 `cleanup`。
3. HEAD 在一個 branch 上（不是 detached）；沒有進行到一半的 merge、rebase、cherry-pick、revert、bisect；沒有 stash；clone 沒有自己的 linked worktree，也沒有取出過的 submodule（submodule 裡的 commit 別處有沒有，不判斷，與 `idd-worktree.sh` 的 exit 7 相同）。
4. `git status` 沒有改動、沒有未追蹤的檔案。被 git 忽略的檔案不算（建置產物），它們跟著資料夾一起消失；`.claude/` 底下例外：`.claude/worktrees` 要是空的，`.claude/.idd` 只能有下面這幾樣（封閉列舉，不得類推），因為 IDD 放在那裡的其他東西（`/idd-edit --correct` 的更正歸檔、附件、run state、紀錄）只存在這個資料夾：與主資料夾那一份逐位元組相同的 `local.json`、`tree-lock*`、`verify-engine/`（`verify-round.py engine-copy` 會再做一份）、`state/` 底下檔名是 `idd-ci-gate-<完整 commit id>.json` 的 CI 閘門結果。clone 的 git 目錄裡 `idd-discarded-changes/` 要不存在或是空的：`idd-plan` 丟掉的 change 只留在那裡（#497），原因會寫出它的名稱。子目錄的 `.claude/.idd/attachments/` 裡也不能有 git 沒有追蹤的檔案（以 `--cwd <子目錄>` 跑的 run 留下的只存本機的附件，#420），原因會寫出每一個。
5. 把 origin 的 branch 與 tag fetch 進這次執行自己的 namespace（`refs/idd-clone-cleanup/<run>/`，不 prune、不跟 tag、不用 remote-tracking 的 refspec：clone 原有的 ref 一個都不刪、不移、不覆寫，不管 `fetch.prune`、`fetch.pruneTags` 怎麼設），`git ls-remote origin` 也成功，而且 clone 裡 origin 的 remote-tracking ref 以外的每一個 ref（branch、tag、其他）都在 origin 上：origin 在本機上有的某個 ref 走得到它，或 origin 有一個 ref 正指著同一個 commit。後者涵蓋 squash merge 之後遠端 branch 已刪的情形：GitHub 留著 `refs/pull/<n>/head`。只看本機上次 fetch 的結果不算數；origin 連不上就留著。namespace 之後刪掉。
6. 第 5 項之後再讀一次 HEAD、所有 ref 與 stash、index、`git status`、`.claude/.idd`、`.claude/worktrees` 、git 目錄的 `idd-discarded-changes/` 底下與子目錄附件資料夾裡的東西，要與第 3 項之前讀到的相同；有任何不同就留著，原因寫「changed while it was checked」。查 origin 要花時間，這段時間裡有人在 clone 裡寫了東西，就不刪。

不檢查的：只有 reflog 走得到的 commit（reset 或 amend 之前的）。

**資料夾裡的其他 git repository（#880）**。六項之外，`idd-clone.py cleanup` 還會找 clone 底下的其他 git repository，找到就留著 clone，以 `5` 結束；`idd-worktree.sh cleanup` 對 worktree 用同一個檢查（`lib/workdirs.py` 的 `nested_repositories`），以 `7` 結束。第 4 項不算被忽略的檔案，所以 `build/` 裡的 repository 只有這個檢查看得到。不算的只有兩種（封閉列舉，不得類推）：

1. git 讀得到、有自己 `.git` 資料夾的 repository，而且不直接放在 `.claude/worktrees` 底下、沒有 `idd-clone.py` 的 mark、沒有自己的 linked worktree 與 submodule、`git status` 是空的、HEAD 與每一個 ref 都有 remote-tracking ref 走得到。建置工具取出的套件通常是這種。
2. 設成 mirror 的 bare repository（`remote.origin.mirror`），套件管理工具的快取是這種。

讀不到的資料夾也算，留著。clone 自己又是別的 clone 的主資料夾，而那個 clone 還在時，也留著。

`idd-clone.py list` 每個 clone 一行，tab 分隔：`#<N>`、路徑、branch、`changes=<有改動的>+<未追蹤的>`、`unpushed=<沒有任何 remote-tracking ref 走得到的 commit 數，依上次 fetch>`、備註（detached、stash 數）。它只讀，不 fetch。連同 linked worktree 與 rest mode 的資料夾一起看，用 § 列出所有工作資料夾 的 `idd-workdirs.py list`。

**fixtures**：`scripts/tests/idd-clone/test.sh`、`scripts/tests/idd-clone-cleanup/test.sh`、`scripts/tests/idd-clone-hooks/test.sh`。

## Cluster branch（`/idd-all-chain`）在哪裡隔離（#850）

`/idd-all-chain` Step 0.5 要求工作樹乾淨、而且在預設 branch 上才建 cluster branch；不符合就停下，不替別的 session 清工作樹。主資料夾被佔用（有別的 session 的改動，或在別的 branch 上）時，chain 改在獨立 clone 裡跑，不用 linked worktree：spec preflight 在 linked worktree 裡會停下（見 § Linked worktree 還適用於哪些工作）。

- **建在哪裡**：`python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" create <最小的 root 號> --repo-root <dir>`，位置是主資料夾的 `.claude/worktrees/clone-<最小的 root 號>/`。之後以 `/idd-all-chain … --cwd <印出的路徑>` 重新開始，cluster branch 建在 clone 裡，chain 的每一張 sub-run 都在那裡做。
- **誰清、什麼時候**：`idd-close` 關掉那張最小的 root 時，Step 6.7 的 `idd-clone.py cleanup` 會清（從主資料夾執行、而且 clone 裡的東西都在 origin 上才刪，條件見 § 清掉 clone）。cluster PR 還沒 push 上去的 commit 會讓它留著。chain 自己不刪任何資料夾。
- 用 `git worktree add` 手動開的 worktree 不在這條路上：它沒有固定位置，`idd-close` 不會清它，只能用下一節的指令列出來，由人決定。

## 列出所有工作資料夾（#850）

`idd-worktree.sh list` 只認 `.claude/worktrees/idd-<N>`。其他名稱、其他位置的 linked worktree，以及獨立 clone，用這個指令看：

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-workdirs.py" list --repo-root <dir> [--no-pr] [--gh-repo <owner/repo>] [--json]
```

它列出這個 repo 的**每一個** linked worktree（`git worktree list` 裡主資料夾以外的全部，不限名稱與位置），加上主資料夾 `.claude/worktrees/` 底下有自己 git 目錄的資料夾（`clone-<N>`、`rest-<N>`、其他名稱），以及 `idd-clone.py create --dir` 放在別處的 clone（#880）。每個一行，tab 分隔，欄位是封閉列舉：

| 欄 | 內容 |
|----|------|
| 種類 | `worktree`、`clone`、`rest`、`other-clone` |
| 路徑 | |
| branch | branch 名稱；detached HEAD 寫成 `(detached HEAD <commit>)` |
| `pr=` | `#<n> open`／`merged`／`closed`（同一個 branch 有好幾個時先列 open 的，再列 merged 的，後面加 `(+k more)`）、`none`、`unknown`、`-`（不在任何 branch 上） |
| `changes=` | `<有改動的檔案數>+<未追蹤的檔案數>`；被 git 忽略的檔案不算 |
| `loose=`／`unpushed=` | worktree：HEAD 走得到、但沒有任何 branch、tag、remote-tracking ref 走得到的 commit 數。clone：HEAD 或本機 branch 上、沒有任何 remote-tracking ref 走得到的 commit 數（依上次 fetch） |
| `own-log=` | worktree：只有這個 worktree 自己的紀錄（它的 HEAD reflog、`ORIG_HEAD`、`FETCH_HEAD`、它自己的 ref）走得到的 commit 數，與 `loose=` 分開算；多半是 amend 或 rebase 之前的版本（#863）。clone 寫 `-` |
| 備註 | `DETACHED`、刪掉資料夾會失去名稱的 commit 數、clone 的 stash 數、`locked`、`prunable`、`folder-missing`、`unreadable` |

- **只列出，不刪。** 它不 fetch、不改任何 ref、不移除任何資料夾，也沒有會刪除的選項。要不要刪由人逐一決定：linked worktree 用 `git worktree remove <路徑>`，`idd-clone.py` 的 clone 用 `idd-clone.py cleanup <N>`。
- **detached HEAD 要先看。** linked worktree 共用 repo 的 ref，所以 `loose` 只會在 detached HEAD 上大於 0：那些 commit 沒有任何 branch 指著。
- **刪掉 worktree 之後，它的 reflog 也不在了（#863）。** worktree 的 HEAD reflog 存在它自己的 admin 目錄（`.git/worktrees/<名稱>/logs/HEAD`），`git worktree remove` 會連它一起刪掉，主資料夾的 reflog 裡也找不到那些 commit。`loose=` 或 `own-log=` 大於 0 而要留的，先替它建 branch、tag 或自己的 ref 再刪。`loose=0` 不代表刪掉不會少任何 commit。
- **只存本機的附件不在 `changes=` 裡（#420）。** git 忽略它們，`git worktree remove <路徑>` 會不說一聲就刪掉。手動刪之前先跑 `git -C <路徑> ls-files --others -- ':(top,glob)**/.claude/.idd/attachments/**'`，有列出檔案就先複製出來。
- **PR 狀態只問一次 `gh pr list`**（最多 1000 筆）。`gh` 沒有回答、帶了 `--no-pr`、或清單到了上限而這個 branch 不在裡面，都寫 `unknown`，不寫 `none`；原因在 stderr 以 `note:` 開頭的一行。從 fork 來、head branch 同名的 PR 不算這個 branch 的。
- 讀不到的數字寫 `?`，不寫 0。
- 結束碼：`0` 已列出（沒有東西可列也是）；`2` 用法錯誤；`3` `<dir>` 不在 git 工作樹裡。

**fixtures**：`scripts/tests/idd-workdirs/test.sh`。

## See Also

- [`cross-repo-cwd.md`](cross-repo-cwd.md) — `--cwd` flag convention；worktree 路徑就是餵給 `--cwd` 的值，本 doc 是它的一個 application
- [`pr-flow.md`](pr-flow.md) — PR vs direct-commit path resolution；每個平行 worktree 各自獨立解析 PR path
- [`chain-flow.md`](chain-flow.md) — sequential `/idd-all-chain` 的 cluster-PR 機制；本 doc 的 fan-out convergence 的相反側


## PR-path branch acquisition（#169 統一註記）

`references/pr-flow.md` 的 concurrent-session isolation 片段自 #839 起指向 `idd-clone.py create`（獨立 clone），與 `idd-implement` Step 0.4 的 tree-lock escalation（#488）相同。`idd-worktree.sh` 仍是 linked worktree 的唯一入口（`.claude/worktrees/idd-<N>/`），適用範圍見 § Linked worktree 還適用於哪些工作。舊 ad-hoc location（`.git/idd-worktrees/`）的既存 worktree 繼續有效（git 獨立追蹤、`idd-workdirs.py list` 列得出來）。
