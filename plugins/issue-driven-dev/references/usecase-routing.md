# Use-Case Routing Reference

「我現在的情況是 X，該跑哪個 skill 帶哪個 flag？」的 single-source-of-truth。

掃這張表先找到你的情境，再跳到對應的 SKILL / contract 文件看細節。

> **哪些由人打、哪些用說的（#457）**：人在 `/` 選單裡只有五個命令：`/idd-issue`、`/idd-all`、`/idd-list`、`/idd-close`、`/idd-release`。表裡其他 `idd-*` 是 Claude 呼叫的 skill（`user-invocable: false`），人在訊息開頭打它的名字不會執行；說出要做的事就好（「#98 先診斷就好」「驗證 PR #123」），或把命令寫在句子裡（「幫我跑 idd-verify #98 --pr 123」），由 Claude 照表帶 flag 呼叫。

---

## Decision tree（先選 path，再選 mode）

```
你正要做什麼？
├── 紀錄一個改動的「為什麼」                                  → idd-issue
├── 釐清根本原因 / 評估方案 / 判定 Complexity                  → idd-diagnose
├── 看 Implementation Plan 給人 approve（Plan tier）          → idd-plan
├── 寫 code（你是 Claude 自己做）                            → idd-implement
├── 看 code 對不對                                          → idd-verify  ← 本表後半段重點
├── 結案 + closing summary                                   → idd-close
├── 一氣呵成跑完整個流程                                     → idd-all
├── 同步 issue body 的 Current Status                       → idd-update
├── 列 open issues 看下一步                                  → idd-list
├── 寫進度報告到 GitHub Discussions                         → idd-report
├── 補一條決策 / 筆記 / 問題到既有 issue                     → idd-comment
├── 既有內容有錯（打錯字、事實錯誤、被推翻的結論）
│   ├── 你自己寫的 comment / 你開的 issue 正文                → idd-edit --correct（就地更正，row 19）
│   └── 別人寫的（含 OWNER 由你以外的人執行時、bot）          → idd-comment --type errata / correction（row 19b）
├── 編輯既有 comment，但不是更正錯誤（補說明、改寫、標示過時）→ idd-edit --append / --prepend-note / --replace（row 19c）
├── 合併了一批 PR，要決定發不發新版                         → idd-release（row 34）
└── 看 / 修 .claude/.idd/local.json config                   → idd-config
```

> **Note**: the decision tree above only covers atomic skill picking. For backlog
> bulk-solve scenarios: every open issue that is ready → `/idd-all` with no issue (**rest mode**, #478:
> only ready issues run, the others are listed in one report); N chosen unrelated issues → `/idd-all #a #b #c` —
> **multi-issue batch mode** (v2.83.0+): a conflict-class-**ordered sequential**
> drain (see row 27 below). True concurrent stateful lanes are deferred; the
> conflict-class taxonomy is the safety contract for manual/future parallelism.
> For hot-emergent ripple from one root, use `/idd-all-chain` instead.

---

## Master use-case routing table

| # | 情境 | Skill | 帶 flag | Contract 文件 |
|---|------|-------|---------|---------------|
| **1** | 單 issue，Claude 全程自己做（最常見） | `idd-issue` → `idd-diagnose` → `idd-implement` → `idd-verify` → `idd-close` | （無） | — |
| **2** | 同一輪 diagnose 涵蓋多個 independent issue | `idd-diagnose #34 #36 #38` | （無 — batch mode 自動觸發） | [batch-and-cluster.md](batch-and-cluster.md) |
| **3** | 多個 issue 共用一個 PR（一次改完）| `idd-implement #34 #36 #38 --pr` → `idd-verify #34 #36 #38` → `idd-close #34 #36 #38` | `--pr` 強制 PR path | [batch-and-cluster.md](batch-and-cluster.md), [pr-flow.md](pr-flow.md) |
| **4** | Implement 委派給 Codex（你跑 `codex exec`，commit 到當前 tree）| Claude `idd-diagnose` → 自己跑 codex → Claude `idd-verify #98 --commits N` | `--commits N`（N = codex commit 數）| [external-agent-delegation.md](external-agent-delegation.md) |
| **5** | Implement 委派給 Codex，Codex 開 PR 回來（最完整 case）| Claude `idd-diagnose` → 自己 / 別處跑 codex → Claude `idd-verify #98 --pr 123` | `--pr 123`（PR 號碼）| [external-agent-delegation.md](external-agent-delegation.md) |
| **6** | Implement 委派給遠端 agent（PsychQuantClaw / Copilot Workspace），開 PR | 同 #5 | 同 #5 | [external-agent-delegation.md](external-agent-delegation.md) |
| **7** | Implement 在某個 branch 但還沒開 PR | Claude `idd-verify #98 --branch <name>` | `--branch <name>` | [external-agent-delegation.md](external-agent-delegation.md) |
| **8** | 一個 PR 涵蓋 2+ issues（不確定有哪些）| `idd-verify --pr 123` | 不帶 issue → auto-discover 從 PR body Refs #N | [external-agent-delegation.md](external-agent-delegation.md) |
| **9** | Plan tier — 改動跨 5+ 檔且 sequence-dependent，動手前要 approval | `idd-diagnose` 判 Plan → `idd-plan` → `idd-implement` | （`idd-plan` 自動接 `idd-implement`）| `skills/idd-plan/SKILL.md` |
| **10** | Spectra-warranted — 公開 API / protocol，有 spec contract | `idd-diagnose` 判 Spectra → `spectra-discuss` → `spectra-propose` → `spectra-apply` → 封存（idd-all Step 3b.6，#480）→ `idd-verify` → `idd-close` | （chain 由 spectra skills 接力）| `rules/sdd-integration.md` |
| **11** | 一氣呵成跑完整個流程（unattended） | `idd-all #98 --pr`（或 `pr_policy: always`） | v2.46.0+：`idd-all` 從 `pr_policy` + `--pr/--no-pr` 解析 `(path, interaction)` tuple;不帶 flag 且 config 缺則默認 `(PR, unattended)`（v2.40.0 backward compat），GitHub 沒有說你能寫入這個 repo 時是 `(direct-commit, attended)`（#192）；verify 乾淨就 merge 並 close（#392，`--review` 停在 verified）；合併後刪掉這次 run 的 branch（#644，`--keep-branch` 保留）| [pr-flow.md](pr-flow.md) |
| **11b** | 一氣呵成跑完,HITL（attended,sub-skill 可問問題）| `idd-all #98 --no-pr`（或 `pr_policy: never`）| v2.46.0+:解析為 `(direct-commit, attended)`,留在當前 branch、不開 PR;verify 乾淨且在預設 branch 上時 push 並 close(#392) | [pr-flow.md](pr-flow.md) |
| **12** | Verify 後有 blocking findings，要進入修復迴圈 | `idd-verify #98 --loop` | `--loop`（ralph-loop 自動驗-修迴圈，每輪用完整 6-AI）| `skills/idd-verify/SKILL.md` |
| **13** | 只想要快速 Codex review（不開 5-Claude team）| `idd-verify #98 codex` | `codex`（engine 切換）| `skills/idd-verify/SKILL.md` |
| **14** | 只想要 5-Claude team review（不跑 Codex）| `idd-verify #98 team` | `team`（engine 切換）| `skills/idd-verify/SKILL.md` |
| **15** | 通用 code review（無對應 issue）| `idd-verify` | （無 issue 號碼）| `skills/idd-verify/SKILL.md` |
| **16** | Bundle close — 一個 PR 在 main merge 後，要關 N 個 issues | `idd-close #98 #105 #107` | （cluster-PR mode 自動觸發；要求 PR 已 merged）| [batch-and-cluster.md](batch-and-cluster.md), [pr-flow.md](pr-flow.md) |
| **17** | Issue body 過時，要把 N 條 comments 收斂到 Current Status | 平常不用做：每個改變 phase 的 skill 結尾自己同步。人自己在 GitHub 補了 comments 時，說「同步 #98 的現況」，由 Claude 呼叫 `idd-update #98`（或 batch `idd-update #34 #36 #38`）| （無）| `skills/idd-update/SKILL.md` |
| **18** | 補一條決策 / 補述到既有 issue（不是 verify findings）| `idd-comment #98 --type decision --body '...'` | `--type` decision/note/question/correction/link/errata | `skills/idd-comment/SKILL.md` |
| **19** | 既有內容有錯（打錯字、事實錯誤、被推翻的結論），而且是**你自己**（目前登入的 gh 使用者）寫的 comment 或開的 issue 正文（verify 報告除外：走 row 19b 的 errata，#538） | `idd-edit comment:<id> --correct (--scope whole-comment \| --section '<heading>') --body-file <file>`；issue 正文：`idd-edit issue:<N> --correct --section '<heading>' --body-file <file>` | `--correct`（就地取代、舊版歸檔且 AI 讀不到；issue 正文只接受 `--section`；只改你自己的內容，沒有 `--override-user-content`；#351）| `skills/idd-edit/SKILL.md` |
| **19b** | 既有內容有錯，但是**別人**寫的（含 OWNER 由你以外的人執行時、bot）——別人的話不就地改 | comment：`idd-comment #N --type errata --target-comment <id> --body '...'`（依作者分流：你自己的 → 委派 `idd-edit --correct`、不另貼；別人的 → 另貼 errata comment、原文不動）；issue 正文（不是你開的，或錯在不屬於任何標題的文字，如最後一條 `---` 之下）：`idd-comment #N --type correction --body '...'` | `--type errata` / `--type correction` | `skills/idd-comment/SKILL.md` |
| **19c** | 編輯既有 comment，但不是更正錯誤 | 加註、不改原意：`idd-edit comment:<id> --append` 或 `--prepend-note`（如補圖說明、標示「此 comment 已過時」）；非更正的改寫：`idd-edit comment:<id> --replace (--scope whole-comment \| --section '<heading>')` | 四種 mode：`--append` \| `--replace` \| `--prepend-note` \| `--correct`（錯誤更正走 row 19）| `skills/idd-edit/SKILL.md` |
| **20** | Spectra-discuss 中途要 comment 回 issue（保留 round-trip context）| `idd-comment #98 --resume-spectra="topic"` | `--resume-spectra="<topic>"` | `rules/spectra-bridge.md` |
| **21** | 第一次跑 IDD，要設 config | `idd-config init` | `init`（first-time setup）| `skills/idd-config/SKILL.md` |
| **22** | 想知道 cwd 落在哪個 candidate / group repo | `idd-config which` | `which`（dry-run resolution）| [config-protocol.md](config-protocol.md) |
| **23** | Monorepo / multi-repo，要把 issue 開到特定 repo | `idd-issue --target owner/repo` 或 `--target group:<label>` | `--target` | [config-protocol.md](config-protocol.md) |
| **24** | 要把 issue tag 給 collaborator | `idd-issue --mention <login>[,<login>...]` | `--mention`（自動 fuzzy match + AskUserQuestion fallback）| `rules/tagging-collaborators.md` |
| **25** | Emergent multi-issue solve from one root — root issue 解到一半 spawn 出 sister bug / follow-up,想全鏈在 1 個 PR review(v2.55.0+ single-root, v2.60.0+ multi-root + DFS/BFS) | `idd-all-chain #N` 或 `idd-all-chain #A #B #C [--bfs]` | （無 — 內部用 `--in-chain` 自動推導 4th mode tuple `(direct-commit, unattended)`）；hard caps per-root depth=3 / global max-issues=10 (v2.60.0+, was 2/5)；eligibility = same-file OR same-skill OR sister-bug；multi-root 時 verify FAIL = per-root halt（其他 root subtree 繼續）| [chain-flow.md](chain-flow.md), [spawn-manifest.md](spawn-manifest.md) |
| **26** | Multi-finding source(transcript / docx / 老師回饋)— 一個 source 含 ≥2 findings 要分流到 mixed routing(部分 new issue、部分 amend 既存 #N comment / edit / update),用一次 invocation 取代手敲 N 次 atomic skill(v2.56.0+)| `idd-issue source.docx`(auto-trigger when ≥2 findings)或 `idd-issue --multi-finding "text"`(force in)| `--multi-finding` / `--no-multi-finding`(override auto-detect);**互斥**`--bundle-mode`;Stage 2 picker AI surface top-3 candidates 不 decide;Stage 3 batch preview confirm;Stage 4 warn-continue dispatch + per-action footer + jsonl run log at `.claude/.idd/issue-runs/<run_id>.jsonl`(commit 進 git；有第三方原話時只留本機，#421)| `skills/idd-issue/SKILL.md` `## Multi-finding source mode` 段落 |
| **27** | N 個 unrelated open issues 想一次解（無 emergent 關係，backlog drain）；不指名、要每一張可以跑的 → **`/idd-all`**（不帶 issue，rest mode，#478：預設 PR path；`--no-pr` 時（#583），或沒有 `pr_policy` 又讀不到你有沒有寫入權時（#192），整個 run 走 direct-commit、只跑 candidate、其餘列在總報告；先接手這個帳號自己開、可以接手的 open PR（#940），已有其他 PR 或 branch 的不接手）| **`idd-all #A #B #C`**（v2.83.0+ multi-issue batch mode）— conflict-class-**ordered sequential** drain：依 `### Conflict Class` 排序（`E`/`D` 先、同資源 `B`/`C` 相鄰序列化、同檔成組、`A` 不拘），逐一跑完整 idd-all pipeline | （無 — 每 issue 讀 `### Conflict Class`，缺則預設 `D_diagnose_first` surfaced）；**sequential**（真並發 stateful lane = deferred，見 worktree-isolation Case A）；`A` 可選 worktree 隔離供事後手動並行；每張 verify 乾淨就 merge 並 close，之間 `git pull --ff-only`（#392）| [parallel-orchestration.md](parallel-orchestration.md)（取代先前「無內建 bulk-solve」註記；conflict-class taxonomy = 並行安全契約；#37 已以 not planned 結案；自動 merge 與 close 由 #392 做進 `idd-all`）|
| **28** | 使用者回報以 **GitHub Discussion** 形式抵達（Q&A / Ideas），要納入 IDD intake | `idd-list --discussions`（surface actionable）→ 人判斷 → `idd-issue --from-discussion <url>`（seed + provenance + draft-and-confirm 回文）| `--discussions` / `--from-discussion` | [discussions-intake.md](discussions-intake.md) |
| **29** | 「之前是不是處理過類似的問題？」— 建案前查重、找舊案考古、引用過往結案紀錄（v2.97.0+，#139）| `idd-find "<free-text query>"`（open+closed 全語料，GitHub relevance 排序 + phase / PR overlay；surfacing-only、read-only）| `--repo` / `--limit N`（filter flags 拒收 → 導流 `idd-list`）| [surfacing-primitives.md](surfacing-primitives.md) |
| **30** | 「當時為什麼這樣決定？」「X 怎麼運作？」— 還原 decision rationale、查歷史脈絡、不想自己翻 issue（v2.99+，#72）| `idd-ask "<自然語言問題>"`（retrieval delegate idd-find backend → top-N 全文 → grounded 合成答案：claim 必附引用 + source priority + `### Referenced Issues`；surfacing-only、read-only、不觸發 diagnose）| `--repo` / `--limit N`（top-N 上限 10）| [surfacing-primitives.md](surfacing-primitives.md) |
| **31** | **issue 已 closed 但事情還要做**（當時判定不用做、事後改變主意 — 合法回程）| 說「重開 #N，因為…」，由 Claude 跑：`gh issue reopen #N` → `idd-comment --type note` 記重啟理由（它自己同步 phase）→ 依「當時為何關」從 diagnose（前提變了）或 implement（純延後）接 | （無 — 全為既有命令組合；判準表見 idd-close SKILL `## Reopen / resume path`）| `skills/idd-close/SKILL.md`（#278）|
| **32** | **需要外部事實 / 文獻 / 生態系調查**（diagnosis 品質依賴 repo 之外的事實；#277，v2.102.2+）| 手動跑 Claude **Deep Research** → `/idd-comment #N --type note` 回填（摘要 + 連結，不貼全文）→ 續 `idd-diagnose`。順序：**接在 diagnose 上**，非 plan 之後 | （無 — 非綁定；`idd-diagnose` 遇訊號會印 pointer）| `skills/idd-diagnose/SKILL.md`「外部事實蒐集」段；邊界表見下 |
| **33** | 一次盤點發現好幾件事卡在同一個前提，要一個地方討論「哪些事一起決定」（#775）| `/idd-issue last`（剛才談的同一個主題）或 `/idd-issue last #N #M …`（指名的 issue）→ 一張 `type=meeting` 的討論 issue；已經有同一主題的就補一則留言 | `last` 是 `idd-issue` 的引數，不是新的 skill | [issue-last.md](issue-last.md) |
| **34** | 合併了一批 PR，想知道下一版會包含什麼、要不要發（#1004）| `/idd-release [plugin]` → 每個 plugin 一段：改了什麼、和 changelog 對不上的地方、建議的版本號；人選了「發布」才發布 | 只給用 `marketplace.json` 發布自己 plugin 的 repo；發布要在自己的電腦上做 | `skills/idd-release/SKILL.md` |

### 內部 corpus vs 外部世界 — 查詢工具邊界表（#277）

| 你要查的是 | 工具 | 性質 |
|-----------|------|------|
| 「之前是不是處理過類似 X、在哪」 | `/idd-find` | **corpus 內**（本 repo issues，open+closed）— ranked hits |
| 「當時為什麼這樣決定 / X 怎麼運作」 | `/idd-ask` | **corpus 內** — grounded 合成答案 + 引用 |
| 文獻 / 既有方案 / 生態系 / 外部事實 | Claude **Deep Research**（手動跑，非 IDD skill） | **外部世界** — 產出經 `/idd-comment --type note` 回填 issue 才進 audit trail |


> **Chain-solve vs bulk-solve semantic 差異**(per #49 cross-link):
> - **`/idd-all-chain #N`**(v2.55.0+, row 25, single-root):**hot-chain from active work** — 1 root + auto-emergent spawn(sister bug / verify follow-up / mid-plan tangential / sister concern detected via spawn manifest)。Bounded by hard caps per-root depth=3、global max-issues=10 (v2.60.0+, was 2/5)。Reviewer mental model:「this thread is complete」。
> - **`/idd-all-chain #A #B #C [--bfs]`**(v2.60.0+ multi-root, [#46](https://github.com/PsychQuant/issue-driven-development/issues/46)):**multi-root forest** — N roots + per-root subtrees。DFS default (rich subtree first) / BFS opt-in (fairness across roots)。Verify FAIL = per-root halt(其他 root subtree 繼續)。Cluster branch `idd/chain-multi-<hash8>-<root1-slug>` for N>1。**部分 cover** #37 use case 若 user 願意手動 list roots,但仍非 zero-arg auto-sequence。
> - **bulk-solve = `/idd-all` 不帶 issue**(rest mode,#478,取代 #37):**cold-start from backlog** — zero-arg,逐張跑 open issue 裡的 candidate,每張各自一個 PR(`--no-pr` 時(#583),或沒有 `pr_policy` 又讀不到你有沒有寫入權時(#192),每張各自一次 push);其他類別與已有 PR 或 branch 的 issue 列在總報告;在這之前先處理可以接手的 open PR(#940)。Reviewer mental model:「all my ready issues, one PR each」。
> - **`/idd-all-chain`** 仍是另一件事:chain 把衍生 issue 併進同一個 PR,user 手動挑 root(N=1 或 N>1);rest mode 不併 PR(chain 成為預設是 #457)。

---

## External-agent verify auto-detect 行為（不帶 input flag 時）

`idd-verify #98`（什麼 input flag 都沒帶）跑這個流程找 diff 來源：

```
1. 本地 unpushed commits ref'ing #98 的範圍:
   RANGE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-ref.py" --range --base origin/<default> 98)
   有值 → 用 $RANGE（fall through，下一步不跑）；exit 3（#98 的 commit 不是最後連續的那幾個）→ 停下，請使用者指定輸入

2. 沒有 commit → 查 open PRs ref'ing #98:
   gh pr list --search "#98 in:body" --state open --json number,body,createdAt \
     | jq 'map(select((.body//"") | test("(^|[^A-Za-z0-9_/-])#98([^0-9]|$)")))'   # 精篩，見 references/pr-issue-matching.md

> ⚠ **`in:body "#N"` 不是精確比對**（#293 / #305）——它會誤中跨 repo 引用（`codex-pro#7` → `#7`）與無關的 PR。search 只能當粗篩，判定必須照 [`references/pr-issue-matching.md`](pr-issue-matching.md) 在 client 端精篩，並檢查 PR 不早於 issue。

   找到 1 PR  → AskUserQuestion「Verify PR #X 還是本地 diff？」
   找到 2+ PR → AskUserQuestion 列全部
   找不到     → fall back HEAD~1（保留 v2.36 行為）
```

避免你忘記加 `--commits N` 或 `--pr N` 結果 verify 空 diff。

完整算法見 [external-agent-delegation.md](external-agent-delegation.md#verify-input-source-modes-v2370)。

---

## Issue ↔ PR 對應強制（PR mode iron rule）

`--pr <N>` 一定先檢查 issue↔PR 對應，**不通過直接 abort 不跑 6-AI**：

| 你打的 | PR body 含 | 結果 |
|-------|-----------|------|
| `idd-verify --pr 123`（無 issue） | 沒任何 `Refs #N` | ABORT — PR 沒 ref 任何 issue |
| `idd-verify --pr 123` | 有 Refs，例如 #98 #105 | 用 discovered set 當 cluster |
| `idd-verify #98 --pr 123` | Refs 含 #98 | 進 6-AI |
| `idd-verify #98 --pr 123` | Refs 不含 #98 | ABORT — correspondence broken |
| `idd-verify #98 --pr 123` | Refs 含 #98 #105（多）| AskUserQuestion 確認 scope |

理由：PR 沒有 issue ref = 不可追蹤的改動，IDD 的審計價值就消失了。詳見 [external-agent-delegation.md](external-agent-delegation.md#issue--pr-correspondence-the-iron-rule)。

---

## 哪些 case 還沒支援（v2.37.0 範圍外）

| 想做的事 | 現況 | 替代 / 何時會做 |
|---------|------|----------------|
| Verify 找到 blocking findings → Claude 自己 push fix 回 PR | 不支援 | v1 走 bounce-back（comment 到 PR 等外部 agent 修）；`--takeover` flag 在 v2 規劃 |
| `idd-handoff #N --to codex` 自動建 RED test + post Agent Contract | 不支援 | 設計上 hands-off — 外部 agent 合規是 opt-in |
| Force-push 中途 detection | 不支援 | 罕見；user 重跑即可 |
| 跨 repo 的 cluster（一次 verify 多 repo 的 PR）| 不支援 | 一個 cluster 必須同 target repo |
| Auto-detect 從 git author 推「這是外部 agent 寫的」 | 不支援 | Authorship ≠ delegation；明確 flag 較清楚 |

---

## 看到不知道走哪條時的 fallback

1. 跑 `/idd-list` 看 issue 在 IDD 裡的 phase（diagnosed / implementing / verified / closed）
2. 問 Claude「現在的 IDD 設定指到哪個 repo」（由它跑 `idd-config which`）
3. 找這張表第一欄關鍵字
4. 都不對 → 開 issue 描述情境，貼到 [psychquant-claude-plugins](https://github.com/PsychQuant/psychquant-claude-plugins/issues)

---

## Versioning

- v2.37.0 — 首次發行（external-agent / PR mode 上線時順便整理）
- 表格按 IDD 版本演進補；新增 use case 時直接加 row + 帶上 contract 文件 link

## 保存與查詢 AI 討論（#331）

| 情境 | 指令／流程 | 邊界 |
|---|---|---|
| 保存指定人與AI對話主題 | `idd-discuss <topic>` | 先產生草稿；目前明確發布要求才可寫入 |
| 同主題新增來源或更正 | `idd-discuss --discussion N` | 穩定topic_id、新source_id；只追加，不蓋掉人工內容 |
| 詢問當初為何這樣決定 | `idd-ask <question> --corpus all` | 合併top-N≤10、精確來源、partial與分歧明示 |
| 只搜尋既有issue知識 | `idd-ask <question> --corpus issues` | 保留既有idd-find backend |
| 討論形成具體工作 | 明確要求後 `idd-issue --from-discussion` | 沿用intake no-auto-file及back-reference規則 |

契約：[discussion-capture](discussion-capture.md)。建立／追加不保證AI正確性、取得完整跨平台
歷史或控制GitHub通知；不確定的寫入結果必須核對，不能以換source_id方式盲重送。
