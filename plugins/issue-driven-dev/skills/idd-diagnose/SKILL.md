---
name: idd-diagnose
user-invocable: false
description: |
  對照 GitHub Issue 找 root cause（bug）或分析需求（feature/refactor）。
  輸出 diagnosis report：原因、影響範圍、修復/實作策略。
  支援 batch mode（v2.34.0+）：多個 #N 依序跑（如 `#34 #36 #38`），各自 post diagnosis comment。
  Use when: issue 建立後、開始寫 code 之前。
  防止的失敗：修了表象，沒修根本原因。
argument-hint: "#issue [#issue ...] [--cwd /path/to/clone] e.g. '#42' or '#34 #36 #38' (batch)"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(grep:*)
  - Bash(find:*)
  - Bash(python3:*)
  - Read
  - Glob
  - Grep
  - AskUserQuestion
---

# /diagnose — 理解問題

> **Cloud session（#416）**：在 Claude Code 雲端 session（`CLAUDE_CODE_REMOTE=true`）裡，GitHub GraphQL 被封鎖：本 skill 的 `gh issue|pr|label|repo` porcelain 與 `gh auth status` 依 [`references/claude-code-remote-tools.md`](../../references/claude-code-remote-tools.md) 改走 REST（讀取用 `scripts/lib/gh-rest.sh`，issue 寫入仍經 `scripts/gh-egress.sh`）。

在寫任何一行 code 之前，先確認你真的理解問題。

## Batch mode（v2.34.0+）

`idd-diagnose #34 #36 #38` 對 3 個 issue **依序**跑完整 diagnose 流程（每個 issue 各自 post diagnosis comment + auto-update phase）。語意同單一 issue，只是包了一層 loop。完整契約見 [batch-and-cluster.md](../../references/batch-and-cluster.md)。

Aggregate report 在最後輸出（每個 issue 的 complexity 判定 + comment URL）。Per-issue abort 不停 batch — 失敗的 issue 標 `aborted` 在 report 裡，使用者個別處理。

## 核心原則

> 不理解問題就動手 = 修表象。修表象 = 問題會回來。

## Cross-repo invocation（v2.40.0+）

支援 `--cwd /path/to/local/clone` flag,讓 diagnose 在指定 local clone 上跑(不依賴 Claude Code session cwd)。Step 0 解析 `--cwd` 後,後續所有 `git`/`gh` 命令依 [`references/cross-repo-cwd.md`](../../references/cross-repo-cwd.md) 的 substitution rule 改寫:

- `git X` → `git -C "$CWD" X`
- `gh issue/pr/repo X` → `gh ... X -R "$GITHUB_REPO"`

完整 algorithm + 失敗模式見 reference 文件。**本 skill 內所有 bash 範例為 cwd-only 寫法以保持可讀性,執行時請套用 substitution rule。**

## Configuration

按 [config-protocol](../../references/config-protocol.md) 解析 target repo:

- `--repo owner/repo` flag → per-invocation override
- Walk-up `.claude/issue-driven-dev.local.json`(`scripts/find-idd-config.sh`:只找 cwd 所在 repo 自己的設定)
- Path / git predicates 自動匹配

**Group/predicate 行為**:`idd-diagnose` 操作既存 issue,只用 path/git 類 predicate。Group config 會 fall through 到 primary repo。

## Execution

### Step 0: Bootstrap Stage Task List（強制)

**在動任何事之前**先用 `TaskCreate` 為這個 stage 建 todo list:

```
TaskCreate(name="clarity_gate_check", description="Step 0.5 (v2.71.0+, #135): read the issue body for ### Clarity Surface unresolved rows; with a person present ask them first (AskUserQuestion, references/clarity-questions.md, #422), refuse if any is left per IC clarity axis hard-refuse rule (类比 PR Gate Check / idd-all-chain #119); backward compat: silent proceed if block absent (legacy pre-v2.71.0 issue)")
TaskCreate(name="read_issue", description="先跑 Step 1 的 diagnosed-body 區塊（#350），再 gh issue view #NNN 讀 title/body/labels/comments；跑 Step 1 的 Type 訊號區塊（#385）與本文 meeting 的採信判斷，照印出的 RESOLVED 決定 `### Type`；本文宣告 meeting 而查不到作者身分時停下（#397）")
TaskCreate(name="existing_work", description="Step 1.6 (#366): 呼叫 scripts/check-existing-work.sh，把證據寫進 Diagnosis 的 `### Existing work`（含 unknown 與 (none)）;只報告，任何 verdict 都不停止")
TaskCreate(name="download_attachments", description="偵測 issue body/comments 的 attachment URL 全部下載到 .claude/.idd/attachments/issue-NNN/,寫 _manifest.json,parse(MCP-first: che-word-mcp / che-pdf-mcp / Read for images)。依 rules/process-attachments.md。忽略附件 = 忽略來源,違反鐵律。")
TaskCreate(name="diagnose_by_type", description="依 issue type 做診斷: bug→RCA / feature→需求分析 / refactor→現狀分析 / docs→敘述性審查 / meeting→Phase A/B/C 審議 Strategy（見 Step 3 meeting-adapted Diagnosis）")
TaskCreate(name="premise_check", description="Step 2.5 (#673): 查證 issue 的前提現在還成不成立，以 6 分量表評分並寫進 Diagnosis 的 `### Premise`（分數 + 一句引證據的理由）；meeting 不評；只寫判斷，不因此停止")
TaskCreate(name="post_diagnosis_report", description="產出 Diagnosis Report 並 comment 到 issue(非只在對話中顯示)")
TaskCreate(name="vagueness_precheck", description="Step 3.4 (v2.50+): Layer V Vagueness Pre-check — 用 .claude/rules/attribute-assessment.md 的 6-point Likert anchors 評 V1 + V4,trigger ≥ 4 跳 Hybrid 3-option (clarify/proceed/escalate),audit trail PATCH 到 Diagnosis comment。Unattended mode 自動 proceed + audit trail。#57: type=meeting 直接短路跳過整個 Layer V,不評 V1/V4")
TaskCreate(name="complexity_assessment", description="Step 3.5: meeting-first 7-step routing 判定 Simple / Plan / Spectra(或 meeting 分支)並寫入 report 的 Complexity 欄位。序列: (1) type=meeting → (2) Layer 1 → (3) Layer V → (4) Spectra → (5) #129 硬閘 → (6) Layer P → (7) Simple 預設(v2.36+ Spectra rename;v2.50+ Layer V;#129 硬閘 + #57 meeting 分支)")
TaskCreate(name="sister_concern_surfacing", description="Step 3.6: re-read posted Diagnosis content + scout session log for sister-concern markers (也有 / sister / 同樣的 / 另外 / etc); per IC_R011 file-by-default (v2.72.0+, see references/ic-r011-checkpoint.md §1.1); PATCH Diagnosis comment with `### Sister Concerns Filed` audit trail (per IC_R011 #528)")
TaskCreate(name="propose_corrections", description="Step 3.8 (#351): 診斷證明 issue body / 既有 comment 已發表的敘述有錯 → Diagnosis comment 加 ### Proposed Corrections（目標、段落、錯在哪、/idd-edit ... --correct 指令）；attended 逐項 AskUserQuestion，unattended 只列不做；絕不自己 PATCH 目標或寫歸檔")
TaskCreate(name="confirm_and_route", description="與使用者確認診斷正確,依 complexity 顯示下一步命令")
TaskCreate(name="stamp_diagnosis", description="Step 5 (#350): 診斷全部做完之後，把 Step 1 印出的 diagnosed-body 寫在 Diagnosis comment 的標題下面；沒寫成就不寫，下一次 /idd-all 會重新診斷")
TaskCreate(name="auto_update_body", description="Step 5: 跑 /idd-update #NNN 同步 issue body Current Status phase → diagnosed（強制，常被漏；同 idd-close 2.18.1 模式）")
```

完成每一步立即 `TaskUpdate → completed`。**靜默完成 = 違規**。**TaskCreate 清單 = 真實的步驟清單；任何寫在 skill 裡但沒列進 TaskCreate 的步驟，都視為 skill 的 bug，必須補進 Task 清單。**

特別提醒:**`post_diagnosis_report` 必須 comment 到 GitHub**,不是只在對話中回答。歷史上多次看到「診斷完但忘了 comment」→ 下次回來看不到脈絡。**`auto_update_body` 同樣常被漏跑** — 跟 idd-close 2.18.0 同樣的坑（narrative Auto-Update section 沒被升成強制 step），於 2.18.1 修正 idd-close、本次（2.19.0）一併修 idd-diagnose。

**沒有貼 Diagnosis 就停下的每一處**，回報的最後一行都是區塊印的 `Diagnose stopped: <原因> — #N …`（區塊沒印就自己寫）：沒有這一行，`/idd-all` 會照舊的 Diagnosis 往下做（#397、#422）。`block-values:` 說值沒填好時不算停下，填好重跑。

**v2.32.0+ tagging 規則**：若 diagnosis comment 中要 @-tag 任何人（例如要通知 owner 看 root cause），**必須**遵循 [`rules/tagging-collaborators.md`](../../rules/tagging-collaborators.md) 5 步協定（gh api → fuzzy match → AskUserQuestion fallback → @login 不用 display name → post 前 verify）。違反 = 通知錯人，不可逆。

---

### Step 0.4: Tracker check（#357）

tracker（`--bundle-mode` 的 Epic、north-star roadmap）不 diagnose，直接呼叫也一樣。對每個 `#N` 跑下面這一段；它不是以 0 結束就停下，把它印的那一行告訴使用者。判定只在 `scripts/tracker-check.py`。

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'   # 區塊自己帶值（#414）：換成這次的 issue 號與 repo，保留單引號
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" || exit 1
# exit 0 = not a tracker. 3 = a tracker. 1 = could not be read. Both stop, before any read-and-write step.
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tracker-check.py" check --repo "$GITHUB_REPO" "$NUMBER" || { echo "Diagnose stopped: tracker — #$NUMBER (tracker-check exited $?); no Diagnosis was written"; exit 1; }
```

### Step 0.5: Clarity Surface PR Gate (v2.71.0+, PsychQuant/issue-driven-development#135)

**Compliance**: this step implements the **third IDD quality axis**(terminology / semantic accuracy)gate per `/idd-clarify` composable primitive design。Per design D2, gate strength is **hard refuse**(類比 PR Gate Check in `idd-close` Step 1.5 + fail-fast in `idd-all-chain` #119)。

**Why this gate exists**:`idd-diagnose` 預設 issue 已 framed correctly,只做 routing + complexity。若 source 用詞有誤 / 隱含 missing-context,diagnose chain 繼承錯誤越走越歪。Step 0.5 gate 強制 user 在 diagnose 之前先處理 `### Clarity Surface` annotation block 內的 surfaced rows(per `/idd-clarify` skill output schema)。

**Rule (SHALL, hard refuse + reason-pattern accept)**:

`(category: state-field-update, scope: gate condition relaxation per #150 Path C pattern + #137 reason-pattern accept)` per [`rules/append-vs-modify.md`](../../rules/append-vs-modify.md)。 Reason literal cited from [Reason pattern registry](../../rules/append-vs-modify.md#reason-pattern-registry) — strict literal `unattended-auto-Step-4.6-deferred`(dot-escaped regex `^unattended-auto-Step-4\.6-deferred$`,case-sensitive)。

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'; CWD='<CWD>'   # 區塊自己帶值（#414），保留單引號；CWD 是 `--cwd` 的資料夾，沒有帶就是目前的資料夾，寫絕對路徑
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" dir="$CWD" || exit 1
stopped() { printf 'Diagnose stopped: clarity — #%s %s; no Diagnosis was written\n' "$NUMBER" "${1}"; exit 1; }
# Read the issue body. A read that fails is not "no block": the step stops (#322).
BODY=$(gh issue view "$NUMBER" --repo "$GITHUB_REPO" --json body --jq '.body') \
  || { echo "✗ Step 0.5: could not read issue #$NUMBER — the Clarity Surface gate was not evaluated" >&2; stopped "could not be read"; }
if ! . "${CLAUDE_PLUGIN_ROOT}/scripts/lib/unattended-state.sh" || ! type is_unattended_for >/dev/null 2>&1 || is_unattended_for "$CWD" \
   || [ "$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" access --repo "$GITHUB_REPO")" != write ]; then
  # Nobody to ask, no way to tell, or nowhere to write an answer. The reader prints one `clarity #N: VERDICT=…` line and exits 1 on refuse.
  printf '%s\n' "$BODY" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/clarity-gate.py" --issue "$NUMBER" || stopped "has Clarity rows without an answer"
else
  # A person is here (#422): the same reader's verdict, but where it would refuse, the rows to ask now, with exit 10.
  printf '%s\n' "$BODY" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/clarity-rows.py" list --issue "$NUMBER" || { [ $? != 10 ] || exit 10; stopped "has Clarity rows that cannot be asked"; }
fi
```

**只有結束碼 0 才往下走。** 結束碼 1 是拒絕，停在這裡。**結束碼 10 是還沒有判定，不是通過**：現在就照 [`references/clarity-questions.md`](../../references/clarity-questions.md) 用 `AskUserQuestion` 問印出的每一列，每列一題、每輪最多 4 題、每題都有「稍後」；不把列抄成散文請使用者打字，也不改請他自己打 `--status` 指令。沒有人回答的列記成「稍後」。答案檔寫好之後跑下面這一段：它一次寫回，再用同一個閘門判一次，還有未回答的列（包含選「稍後」的）就以 1 結束，不 diagnose。呼叫者帶了 `UNATTENDED MODE` directive 時不問，結束碼 10 就當作拒絕，自己印 `Diagnose stopped: clarity — #N …`。

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'; ANSWERS='<FILE>'; SCRUB_LEVEL='<SCRUB>'   # 區塊自己帶值（#414）；等級依 rules/privacy-scrubbing.md
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" file="$ANSWERS" scrub="$SCRUB_LEVEL" || exit 1
stopped() { printf 'Diagnose stopped: clarity — #%s %s; no Diagnosis was written\n' "$NUMBER" "${1}"; exit 1; }
abort() { printf 'ABORT: Step 0.5: %s; the answers are still in %s\n' "${1}" "$ANSWERS" >&2; stopped "got no answers written"; exit 1; }
BODY=$(gh api "repos/$GITHUB_REPO/issues/$NUMBER" --jq '.body // ""') || abort "could not read issue #$NUMBER"
NEW_BODY=$(printf '%s' "$BODY" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/clarity-rows.py" apply --answers "$ANSWERS") || abort "no answer was written"
if [ "$NEW_BODY" != "$BODY" ]; then   # 全部選「稍後」時沒有東西要寫
  [ "$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" access --repo "$GITHUB_REPO")" = write ] || abort "no write access to $GITHUB_REPO"
  # 正文原本就有的 @login 已經發布過，再寫一次不會多通知人；答案新加的不列進去，照樣被擋
  OLD=$(mktemp) || abort "no temporary file"
  printf '%s' "$BODY" > "$OLD"; KNOWN=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-edit-helper.py" existing-mentions "$OLD"); rm -f "$OLD"
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit "$NUMBER" --repo "$GITHUB_REPO" --body "$NEW_BODY" --scrub-attested "$SCRUB_LEVEL" ${KNOWN:+--mention-attested="$KNOWN"} \
    || abort "gh-egress.sh edit did not write them (exit $?, see above)"
fi
printf '%s\n' "$NEW_BODY" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/clarity-gate.py" --issue "$NUMBER" || stopped "has Clarity rows without an answer"
```

寫回被拒、訊息是 `exit 11` 時，擋下的是答案裡的 `@login`（正文原本就有的不擋）：照 [`references/clarity-questions.md`](../../references/clarity-questions.md)〈怎麼記〉改答案檔，重跑同一個區塊。

讀取規則都在 `scripts/clarity-gate.py`（檔頭有完整說明），這裡只列會影響判定的幾條：

- code fence 裡的內容先去掉（#181）；block 從 `### Clarity Surface` 開頭的那一行起，到下一個一到三級標題為止（#322）。
- Status 欄由表頭找，逐列讀那一格。合法值是封閉列舉，只有這五個，不得依拼法相近類推：`surfaced`、`deferred`、`resolved`、`dismissed`、`passed`（照原樣拼寫，後面可以接空白與說明，例如 `resolved @ <時間> (reason: …)`）。
- 不在這五個之內的值（例如 `open`）、空的 Status 格、表頭沒有 Status 欄的表，都算未解決，訊息會列出那一列寫了什麼（#322）。

**Behavior scenarios**(per spec `idd-diagnose-clarity-gate`):

| Body state | Step 0.5 action |
|---|---|
| Any of the REFUSE rows below, a person present and write access to the repo (#422) | ASK first (exit 10), write the answers back, judge again; REFUSE when a row is still unanswered |
| Has block with ≥1 `surfaced` row | REFUSE + actionable message |
| Has block with ≥1 `deferred` row (no reason / legacy reason / non-registry-cited reason) | REFUSE + retry hint message (clarify-failed / manual defer cases) |
| Has block with ≥1 `deferred` row reason = `unattended-auto-Step-4.6-deferred` (v2.74.0+, #137) | PROCEED-with-warn (emit audit line to stderr; `/idd-all` Phase 6 Action items section surfaces for human review) |
| Has block with ≥1 row whose Status is none of the five values (#322) | REFUSE + the five values and what the row says |
| Has block, all rows `resolved` / `dismissed` / `passed` | PROCEED to Step 1 |
| No `### Clarity Surface` block(legacy pre-v2.71.0) | PROCEED with log line |

**Why hard refuse not warn-continue**:

- 同 `idd-close` Step 1.5 PR Gate Check precedent(unmerged PR exists → 拒 close 直到 user 處理 PR state)
- 同 `idd-all-chain` #119 reasoning:「fail-fast 強制 explicit choice,消除 silent partial-success」
- Warn-continue 會讓 `### Clarity Surface` annotation 被 silently ignored = 整個 `/idd-clarify` skill 沒用,違反 codify 初衷
- Dismiss 是 1-step 操作(`/idd-clarify #N --status dismissed=<idx>,<reason>`),refuse + easy-dismiss 等價於 explicit choice — 不擾人
- 有人在場時「先問」（#422）不改這個方向：沒有回答、選「稍後」、問不了，閘門照樣拒絕

**Unattended mode contract (v2.74.0+, #137)**:

`#137` 收斂為 Option D — reuse existing `deferred` enum + registry-cited reason literal `unattended-auto-Step-4.6-deferred`(see `rules/append-vs-modify.md` § Reason pattern registry)。

- `/idd-clarify` Step 4.8.A unattended detection → 寫 `deferred` rows with reason literal
- `/idd-diagnose` Step 0.5 gate(本 step)→ 不問（#422 的發問只在有人在場時）;per-row reason scan,registry-cited → PROCEED-with-warn,non-registry → REFUSE(legacy backward-compat 保留)
- `/idd-all` Phase 6 final report → surface auto-deferred rows 到「Action items」section(per #137 Strategy)

完整 lifecycle 見 #137 closing summary;reason literal 集中 source 在 [Reason pattern registry](../../rules/append-vs-modify.md#reason-pattern-registry)。

完整 unattended decision space 待 #137 ship 後 codify(可能 options:auto-dismiss / hold-and-flag / hard-fail)。當前 implementation 走 hard-fail 預設,可由 #137 改進。

---

### Step 1: 讀取 Issue

讀正文**之前**先跑下面這一段，記下它印的 `#N diagnosed-body: <64 個字元>`（#350）。它是這時候的正文的 digest，不含 `idd-update` 管的 `## Current Status`（那一塊被別的東西改過時，digest 含「改過」這件事，所以那一塊也要讀；正文有 `<!-- idd:status-changed … -->` 那一行時，被換掉的字只在 GitHub 的編輯紀錄裡，讀得到就讀，讀不到就在 `### Root Cause / Analysis` 寫明）；Step 5 把它寫進 Diagnosis，之後 `/idd-all #N` 才看得出正文有沒有變。順序不能反過來：先讀正文再算，中間的改動就看不出來。只跑這一次；讀不到就不記，Step 5 不寫，診斷照常做。

```bash
# >>> diagnosed-body
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'   # 區塊自己帶值（#414）：換成這次的 issue 號與 repo，保留單引號
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" || exit 1
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/diagnosis-resume.py" body-digest --repo "$GITHUB_REPO" --issue "$NUMBER" \
  || echo "→ #$NUMBER diagnosed-body: none — Step 5 writes no stamp, and the next /idd-all diagnoses again"
# <<< diagnosed-body
```

```bash
gh issue view $NUMBER --repo $GITHUB_REPO --json title,body,labels,comments
```

識別 issue type：bug / feature / refactor / docs / meeting。（`meeting` = 使用者驅動的審議 / 決策 issue —— 在 Step 3.5 routing 最優先分流走 meeting Strategy，不進 code 複雜度評估）

**Type 解析順序（可機械判定；round-5 verify HIGH fix —— 支撐「type 是確定性欄位」的前提）**：`idd-issue` 建立時把 type 同時寫進 GitHub label（`--label <type>`）與 body 的 `## Type` heading。讀取優先序：(1) **GitHub label** 中的 type 值為主（`gh issue view --json labels`）——type label 都指向同一個 type 時才算（哪些名稱是 type label、哪些算同一個 type，見下方〈Type 訊號〉）；**兩個以上**（例如維護者在既有的 `bug` 上又加了 `meeting`）視同沒有 type label，走 (2)，並在 `### Root Cause / Analysis` 寫明哪幾個 label 衝突、請維護者移除其一（#383 verify r6）；(2) label 無 type 時讀 body `## Type` heading——**但本文寫的是 `meeting` 時，只有下方採信判斷印出 `BODY_MEETING_TRUSTED=yes` 才採用**；查不到作者的身分時停下，不寫 Diagnosis（#397，見採信條件）；作者不是 repo 成員時當作本文沒有 type 訊號，走 (4)，並在 Diagnosis 的 `### Root Cause / Analysis` 寫一句「本文宣告 meeting，但 issue 作者不是 repo 成員；要走 meeting，由維護者加 `meeting` label」；(3) 兩者衝突 → **label 勝**（label 是 idd-issue 的 canonical 寫入、且 filter/自動化以 label 為準）；(4) 兩者皆無 type 訊號 → 依內容推斷，**推斷永遠不得產生 `meeting`**（meeting 只來自 type label 或受信任作者的本文，避免把一般 issue 誤判成 meeting 而跳過複雜度評估）。

**Type 訊號（#385）**：上面順序裡的 (1) 到 (3) 由下面的區塊判定，不用眼睛讀 label 與本文。區塊印一行 `#N type signals: LABEL=… LABEL_NAMES=… BODY=… DECLARES_MEETING=… RESOLVED=…`；每個欄位的值都出自封閉的集合，不含 issue 的原文。

```bash
# #385: 行首帶 issue 號，batch 模式逐張跑時不把上一張的結果套到下一張
TS_LINE=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/issue-labels.py" type-signals --repo "$GITHUB_REPO" --issue "${NUMBER#\#}")
case "$TS_LINE" in
  *" RESOLVED="*|*": unavailable") printf '%s\n' "$TS_LINE" ;;
  *) printf 'type signals: unavailable\n' ;;   # issue 號不是數字，或 helper 沒有印出結果
esac
```

IDD type label 是封閉列舉：只有下表七個名稱是 type label，不得依性質相似類推（`chore`、`question`、`epic`、`P1` 都不是）。label 名稱不分大小寫。本文 `## Type` 的值用同一張表讀。這張表只有一份，在 `scripts/issue-labels.py` 的 `TYPE_LABELS`（`idd-issue` 建 issue 時用它挑 label，#439）；下表是給人看的抄本，由測試對照，兩者不一致時以程式為準。

| type | label 名稱與本文的值 |
|---|---|
| `bug` | `bug` |
| `feature` | `feature`、`enhancement` |
| `refactor` | `refactor` |
| `docs` | `docs`、`documentation` |
| `meeting` | `meeting` |

所以別名只有兩個：`enhancement` → `feature`、`documentation` → `docs`（GitHub 預設的 label 是這兩個名稱）。別名永遠不會產生 `meeting`：`meeting` 那一列只有 `meeting` 一個名稱。「兩個以上 type label」指的是不同 type 的 label：`bug` 加 `enhancement` 是兩個（`LABEL=conflict`，`LABEL_NAMES` 列出是哪幾個）；`feature` 加 `enhancement` 是同一個 type。本文的值不在表內（`BODY=out-of-set`：`chore`、沒填的樣板 `{bug / feature / …}`）或一行寫了兩個 type（`BODY=ambiguous`：`bug / feature`）時，視同本文沒有 type 訊號。

照 `RESOLVED` 寫 `### Type`。封閉列舉，只有這四列，不得依性質相似類推：

| 區塊印出 | `### Type` |
|---|---|
| `RESOLVED=bug`、`feature`、`refactor`、`docs` 或 `meeting` | 那個值。`RESOLVED=meeting` 只會來自 `meeting` label |
| `RESOLVED=body-meeting` | 本文宣告 meeting、沒有 type label 蓋過它：下方採信判斷印出 `BODY_MEETING_TRUSTED=yes` 才寫 `meeting`；印出 `Diagnose stopped:` 時停下；否則依內容推斷，不得是 `meeting`，並照上面 (2) 寫說明 |
| `RESOLVED=infer` | 沒有訊號：依內容推斷，寫 `bug`、`feature`、`refactor`、`docs` 之一，不得是 `meeting` |
| 印出 `unavailable` 時 | 再跑一次這個區塊。仍然 `unavailable` 時不停止診斷：改用本 step 開頭 `gh issue view` 讀到的 labels 與本文，照上面那張表與這裡的前三列判讀（本文 meeting 仍要過採信判斷），並在 `### Root Cause / Analysis` 寫一句「type 訊號的區塊讀不到這張 issue，label 與本文是人工判讀的」 |

**`### Type` 那一行的開頭只能是這五個值之一**：`bug`、`feature`、`refactor`、`docs`、`meeting`（封閉列舉）。label 名稱不是 type：label 是 `enhancement` 的 issue 寫 `feature`，label 是 `documentation` 的寫 `docs`。gate 讀這一行開頭的字（`idd_diagnosis_type`），開頭不是這五個值之一就讀成 `unknown`。

**`### Type` 那一行只寫採用的值**：可以在值後面加括號說明來源，但**不得以沒有採用的宣告開頭**——gate 只讀這一行開頭的字，寫成「meeting → feature（本文宣告 meeting，未採用）」會被讀成 meeting，等於把駁回的宣告又寫回去（#383 verify r6）。沒有採用的 meeting 寫在 `### Root Cause / Analysis`。

**本文 meeting 的採信條件（#383 verify r5）**：`### Type` 寫 `meeting` 會讓 actionability gate 不評 Complexity 訊號，而 Diagnosis 是以維護者帳號貼出、通過作者過濾的。若照抄外部作者在本文寫的 `## Type: meeting`，作者改本文之後下一次 `/idd-all`（正文變了，它會重跑本 skill，#350）就能關掉 Complexity 訊號。所以本文的 `meeting` 只採信 issue 作者的 `author_association` 是 `OWNER`／`MEMBER`／`COLLABORATOR`（與受信任 Diagnosis 的過濾同一組）。type label 照舊信任：手動加 label 需要 triage 以上權限；issue form、template 或 workflow 自動加的 label 則是維護者事先設定的，等同維護者的意思。這條規則是本 skill 對模型的指示，不是程式強制。

**查不到作者身分時停下（#397）**：一次 API 失敗若改由內容推斷 type，可能得到 code 的 Complexity tier，unattended `/idd-all` 就會把維護者的會議 issue 照 code 流程 implement。所以查詢失敗（或回答裡沒有這個欄位）時隔兩秒再查一次，只再一次；仍然查不到，而本文宣告 meeting、沒有 type label 蓋過它（`RESOLVED=body-meeting`）時，區塊印出 `Diagnose stopped: author lookup — …` 並以 1 結束。這時**停止本 skill**：不貼 Diagnosis、不跑後面任何一步（包含 phase 更新），回報的最後一行就是那一行；batch 模式把這一張標 `aborted`，繼續下一張。attended 與 unattended 都一樣，不提問。本文沒有宣告 meeting 的 issue 用不到這個結果，照常診斷。區塊連 issue 都讀不到、印出 `type signals: unavailable` 時由你判斷：前面的 Type 訊號區塊印過 `RESOLVED=body-meeting`，或你讀到的本文 `## Type` 是 `meeting` 而沒有 type label，就照同樣的方式停下，自己印那一行。印出 `block-values:` 開頭的行時，是區塊裡的 issue 號或 repo 沒有換成這次的值，還沒有查過作者：填好再跑這個區塊，不要因此停止診斷，也不要印 `Diagnose stopped:`。

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'   # 區塊自己帶值（#414）：換成這次的 issue 號與 repo，保留單引號
# 值沒有換掉或不是 issue 號時停在這裡、什麼都不查，才不會把「沒填值」當成「查不到作者」（#397）
# 先剝掉開頭的 `#`（`/idd-diagnose #7` 的寫法），那也是有效的 issue 號（PR #398 review）
ISSUE_AUTHOR_ASSOC=""; ISSUE_NUM="${NUMBER#\#}"
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$ISSUE_NUM" repo="$GITHUB_REPO" || exit 1
for LOOKUP in 1 2; do   # #397: 失敗或沒有這個欄位時再查一次，只再一次
  ISSUE_AUTHOR_ASSOC=$(gh api "repos/$GITHUB_REPO/issues/$ISSUE_NUM" --jq '.author_association // ""' 2>/dev/null) || ISSUE_AUTHOR_ASSOC=""
  if [ -n "$ISSUE_AUTHOR_ASSOC" ]; then break; fi
  if [ "$LOOKUP" = 1 ]; then sleep 2; fi
done
case "$ISSUE_AUTHOR_ASSOC" in OWNER|MEMBER|COLLABORATOR) BODY_MEETING_TRUSTED=yes ;; *) BODY_MEETING_TRUSTED=no ;; esac
# 行首帶 issue 號：batch 模式逐張跑時，不得把上一張的判定套到下一張（r6 #22）
printf '#%s issue author association: %s → BODY_MEETING_TRUSTED=%s\n' "$ISSUE_NUM" "${ISSUE_AUTHOR_ASSOC:-unknown}" "$BODY_MEETING_TRUSTED"
# #397: 兩次都查不到時，只有本文宣告 meeting、沒有 type label 蓋過它的 issue 才停；其他 issue 用不到這個結果
if [ -z "$ISSUE_AUTHOR_ASSOC" ]; then
  TS_LINE=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/issue-labels.py" type-signals --repo "$GITHUB_REPO" --issue "$ISSUE_NUM" 2>/dev/null) || TS_LINE=""
  case "$TS_LINE" in
    *" RESOLVED=body-meeting")
      printf 'Diagnose stopped: author lookup — #%s declares meeting in its body, and two lookups did not say who its author is; no Diagnosis was written. Run /idd-diagnose #%s again, or a maintainer adds the meeting label.\n' "$ISSUE_NUM" "$ISSUE_NUM"
      exit 1 ;;
    *" RESOLVED="*) ;;
    *) printf 'type signals: unavailable — check by hand whether the body declares meeting (#397)\n' ;;
  esac
fi
```

### Step 1.5: 下載 Attachment(強制)

依 [`rules/process-attachments.md`](../../rules/process-attachments.md),helper script 處理機械工作:

```bash
# #325: 帶上已解析好的 $CWD 與 $GITHUB_REPO。不帶時 script 從 session cwd 找 target repo、把附件寫在 session cwd,`--cwd` 跑的 issue 會被當成沒有附件
IDD_CALLER=idd-diagnose bash "${CLAUDE_PLUGIN_ROOT}/scripts/process-attachments.sh" download "$NUMBER" --cwd "${CWD:-$PWD}" --repo "$GITHUB_REPO"
```

Exit code:
- `0` — 下載完成(或 issue 無 attachment:不寫 manifest,#404)
- `1` — 部分檔案下載失敗(error 條目已寫進 manifest,警告 surface 給使用者)
- `2` — usage / repo resolution 失敗,或 manifest 損毀而裡面有只存本機的條目(#420:不覆寫,請使用者手動修)

下載完成後 **必須** 用 MCP-first parser 讀檔案內容(由 Claude 而非 script 處理):

| 副檔名 | 工具 |
|--------|------|
| `.docx` | `che-word-mcp` MCP tool;fallback `pandoc -f docx -t markdown` |
| `.pdf` | `che-pdf-mcp` MCP tool;fallback `pdftotext` |
| `.png` / `.jpg` / 等圖片 | `Read` tool(多模態直讀) |

把 attachment 摘要納入 diagnosis 的 source-of-truth,在 Diagnosis Report 引用時用相對 path:`.claude/.idd/attachments/issue-NNN/檔名`。

**沒有 attachment** → script 印 `has no attachments` 後 exit 0,不留 manifest,Diagnosis Report 標明「issue 無 attachment」。

**只存本機的附件(#420)** → issue 的 `### Local attachments（僅存本機的附件）` 表格列的檔案從來沒有上傳,下載拿不到。這個工作樹裡有檔案就照上表讀;stderr 寫出主工作目錄有的,讀那個路徑;其餘 stderr 說「這個工作目錄沒有」或「never uploaded」的,Report 標明「attachment X 沒有上傳,也不在這個工作樹裡,未讀取」。

**有 attachment 但 fetch 失敗** → script 把 error 條目寫進 manifest,Report 標明「attachment X 未能讀取,後續分析可能不完整」(禁止靜默)。

### Step 1.6: Existing work（#366，只報告，**絕不停止**）

診斷是唯讀的，所以這一步只把「這張 issue 現在有沒有 PR 或 branch 在處理」寫進 Diagnosis，**不論 verdict 是什麼都不 abort、不 exit**；擋不擋是開工的 skill（`idd-all`、`idd-all-chain`、`idd-implement`）的事。查詢只有一個實作 `scripts/check-existing-work.sh`（契約 [`references/pr-issue-matching.md`](../../references/pr-issue-matching.md)）。

```bash
EW_JSON=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-existing-work.sh" --cwd "$CWD" "$GITHUB_REPO" "$NUMBER") || EW_JSON='{}'   # 不是空字串：jq 收到空輸入什麼都不印，verdict 會變成空的
printf '%s' "$EW_JSON" | jq -r --arg n "$NUMBER" '.issues[$n] // {verdict:"unknown",reason:"lookup produced no result",evidence:[]}
  | "→ Existing work: verdict=\(.verdict) \(.reason)", (.evidence[] | "   \(.kind) \(.ref) \(.head // .branch // "")\(if .trusted == false then " (shown only)" else "" end)")'
```

把結果整理成 Diagnosis 的 `### Existing work`：逐條列出證據（種類、PR 或 branch、連結），`(none)` 與 `unknown`（連同原因）都要寫出來，不得省略成沒有這一節。E2 與 E6 只是脈絡，要明寫「只提及／只有 commit 引用，不代表有人在做」。E7 是 issue 自己的 Current Status 點名的 PR；帶 `"trusted": false` 的（作者沒有寫入權）同樣只是脈絡。

**工作在別張 issue 的分支上（#755）**：這張的解法若是把另一張 issue #M 還沒合併的分支修完、合併，而不是在自己的分支上另做，就在 `### Existing work` 加固定寫法的一行：`工作在 #M 的分支上`，後面括號寫分支名與理由。M 是分支名 `idd/M-…` 上的那個號碼；上面的查詢只查這一張自己的，查不到它。Step 5 的 `idd-update` 會把這一行寫進正文的 `### Blocking`，`/idd-all #N` 停下時就說先跑 `/idd-all #M`。

### Step 2: 依類型診斷

#### Bug → Root Cause Analysis（v2.90.0+ #209: superpowers delegation）

**Pre-flight（強制）** — per spec `superpowers-integration`「Dual pre-flight at delegation sites」：

```bash
NUMBER='<N>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" || exit 1
"${CLAUDE_PLUGIN_ROOT}/scripts/check-plugin-presence.sh" \
  claude-plugins-official superpowers systematic-debugging \
  || { echo "Diagnose stopped: superpowers — #$NUMBER (see above); no Diagnosis was written"; exit 1; }
```

缺 plugin 或缺目標 skill → helper 印出含一步安裝指令（`claude plugin install superpowers@claude-plugins-official`）的錯誤，**立即 abort**。不做內建 fallback、不 silent degrade（#209 D2）。**注意（#209 F10 → #212 已解）**：pre-flight 現亦查 `claude plugin list --json` 的 enabled 狀態 — installed-but-disabled 會在 pre-flight 即 exit 3 並印一步 `claude plugin enable` 指令；claude CLI 缺席時 graceful degrade 回磁碟檢查（警告可見）。

**執行框架 = `superpowers:systematic-debugging`（canonical process source）**：invoke `Skill(skill="superpowers:systematic-debugging")`，依其紀律完成重現 → trace → 假設形成（一次一個假設、證據先於修法）。IDD 不再內嵌自己的 RCA 步驟敘述 — 除錯 process 以 superpowers 為 single source（#209 D3）。

**IDD wrapper 紀律（不 delegate）**：root cause 的產出仍寫入下方 Step 3 的 Diagnosis Report 模板並 comment 到 issue；證據引用 attachment 用 repo 相對 path；假設陳述格式「我認為 root cause 是 X，因為 Y」進 `### Root Cause / Analysis` 區段。

> **(Opt-in) 多子系統平行 fan-out（v2.83.0+, #182）**：當 root cause *橫跨 N 個獨立子系統 / 假設*（例如一個 code-gen contract + 一個 cache-invalidation footgun + 一個 sister-occurrence sweep），可選擇用 **Workflow tool** fan out — 每個子系統一個 read-only investigator 平行 trace，再用一個 synthesis agent 把 findings 併成單一 Diagnosis Report。**single-agent 仍是 default**（簡單 issue 不 fan out）。synthesis **必須引用 ≥2 個 investigator leg** 的 file 參照（fan-out 的價值正是 cross-leg 重新框定 —— 一個 leg 的 reads 會修正另一個的 framing）。high-stakes findings 可用 **adversarial-verify variant**：fan out N 個 skeptic 各自試圖 refute 一個假設、通過才進 report。opt-in only —— auto-detect「N 子系統」本身模糊、且 fan-out 乘上 token spend。**所有 fan-out agent（investigator / synthesis / skeptic）的 dispatch model 依 idd-verify 的解析規則顯式指定**（`IDD_AGENT_MODEL` else `opus`，非法值 fail-loud；#205——不指定會繼承 session main-loop model，高階 session 下重演 quota 撞牆）。契約見 [`references/parallel-orchestration.md`](../../references/parallel-orchestration.md)。

#### Feature → 需求分析

1. **拆解需求**
   - Issue 要求的每個功能點列出來
   - 模糊的地方標出來，詢問使用者

2. **影響範圍**
   - 需要改哪些檔案？
   - 有沒有既有的 pattern 可以參考？

3. **實作策略**
   - 有幾種做法？各自的 trade-off？
   - 推薦哪種？為什麼？

#### Refactor → 現狀分析

1. **為什麼要重構**
   - 現在的問題是什麼？（效能？可讀性？耦合？）

2. **風險評估**
   - 改動範圍多大？
   - 有沒有 test coverage 保護？
   - 有沒有隱藏的依賴？

3. **重構策略**
   - 一步到位還是漸進式？
   - 如何確保行為不變？

#### 外部事實蒐集 — Deep Research 非綁定 pointer（#277，v2.102.2+）

診斷需要**外部世界**的輸入（非本 repo corpus）時，於 finalize diagnosis **之前**印一行非綁定建議（#111 superpowers hand-off 同款形狀 — 純建議、不檢查 presence、不建依賴、不阻塞）：

> 💡 本 issue 涉及外部事實蒐集（文獻 / 既有方案 / 生態系現況）— 建議先跑 Claude 的 **Deep Research**，產出以 `/idd-comment #N --type note`（摘要 + 連結，**不貼全文** — #116 notification 教訓）回填本 issue，再繼續 diagnose。

**觸發訊號**（示例）：需要文獻回顧、競品 / 既有方案調查、外部 API / 規格現況、領域事實查核。**反例**（不觸發）：純內部 code 診斷、repo 歷史查詢（那是 `/idd-find`・`/idd-ask` 的 corpus 內範疇）、已附足夠 attachment 的 issue。訊號詞過寬會讓每張 issue 都被建議 research — 判準是「diagnosis 的品質是否依賴 repo 之外的事實」。

**Canonical 順序**：deep research **接在 diagnose 上**（diagnose 之前或之中，作為診斷輸入）— **不是** plan 之後、verify 之前。research 與 implement **不互斥**：research 是 diagnose 的補強輸入（回顧 / 事實），implement 是規劃定案後的實踐 — 兩者是不同 phase 的不同工作，不是二選一。

### Step 2.5: Premise check（#673）

寫 report 之前，判斷這張 issue 的前提現在還成不成立，寫進 Diagnosis 的 `### Premise`。舊 issue 的問題可能已經被別的改動解決、它提到的檔或行為可能已經不存在，或後來的決定已經取代它；label 與 Complexity 都不帶這件事。`type=meeting` 不評、不寫這一段。

先查證，再評分。至少做到：正文指名的檔、函式、指令、設定，現在還在不在；正文描述的行為，現在的程式還是不是那樣；issue 建立之後，有沒有 comment、別的 issue 或已合併的 PR 改掉或取代了它。

評分用 6 分量表，沒有中間點。看內容，不看用詞或建立多久：「很久了」本身不是前提不成立的證據。

| 分數 | 意思 | 例子 |
|------|------|------|
| 1 | 確定成立 | 重現了問題，或在現在的程式裡指得出缺少的行為 |
| 2 | 成立 | 沒有重現，但正文指的程式還在、行為與描述相同 |
| 3 | 大致成立 | 檔搬了或改了名，或一部分已經做掉，剩下的部分還值得做 |
| 4 | 不確定 | 查不到正文描述的行為，也查不到它被改掉的證據 |
| 5 | 大概不成立 | 後來的 PR 看起來已經解決它，或後來的決定與它的 Expected 相反 |
| 6 | 確定不成立 | 指名的檔或功能已經移除，或問題已經修好而且有測試 |

格式固定（`/idd-all` 的 rest mode 以程式讀這一行）：`- **Premise**: <分數> — <理由>`，一行，理由引用證據（檔與行號、commit、PR 或 comment），不寫「感覺過時」。

**這一步只寫判斷，不停止診斷，也不關 issue。** 使用者指名這張 issue 時照常往下走，4 分以上在對話裡說出來，由使用者決定。不指名 issue 的 `/idd-all`（rest mode）在實作之前讀這個分數：4 到 6 分、或沒有這一行，就不實作、列進總報告由人決定。

### Step 3: 輸出 Diagnosis Report

產生 diagnosis report 並 **comment 到 issue 底下**（預設行為）：

```markdown
## Diagnosis

### Type
{bug / feature / refactor / docs / meeting}

### Root Cause / Analysis
{bug: root cause + evidence}
{feature: requirements breakdown}
{refactor: current state + problems}

### Existing work
{Step 1.6 的結果：每條證據一行（E1/E2/E3/E4/E6/E7 + PR 或 branch + 連結）；沒有則寫 `(none)`；查詢失敗寫 `unknown` 與原因；解法是收尾別張的分支時另加一行「工作在 #M 的分支上」}

### Premise
- **Premise**: {1-6} — {一句理由，引用查到的證據；見 Step 2.5。meeting 不寫這一段}

### Impact
- 影響的檔案：...
- 影響的使用者流程：...

### Strategy
{具體的修復 / 實作計畫}
- [ ] 改 A
- [ ] 改 B
- [ ] 加測試 C

### Conflict Class
{A_parallel_safe / B_resource_serialize / C_shared_module_coord / D_diagnose_first / E_verified_close}
{一行 justification；`B`/`C` 必須 named 出共享資源（DB / upload endpoint / submodule）}

### Complexity
{Simple / Plan / Spectra}
{如果 Plan，列出觸發的 Layer P 信號}
{如果 Spectra，列出 Layer 2 + Layer 3 觸發項}

### Risks
{可能出錯的地方}

### Residue
{Foresay §4.6 — issue 意圖中*無法 operationalize* 的部分（它的 purpose / horizon）。明確標記，不靜默丟棄。無殘留則寫 (none)}
```

```bash
# （#226）egress 經 gh-egress.sh 派送：$SCRUB_LEVEL 依 rules/privacy-scrubbing.md 解析
# （third-party=enforce / own-public=warn / private=light），派送前先跑 LLM 隱私自審；
# 有 @mention 時另帶 --mention-attested（rules/tagging-collaborators.md 5-step 後）。
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" comment $NUMBER --repo $GITHUB_REPO --body "$DIAGNOSIS_REPORT" --scrub-attested "$SCRUB_LEVEL"
```

> **`type=meeting` 的 meeting-adapted Diagnosis（#57）**：當 issue type 是 `meeting` 時，`### Strategy` 段改用 **Phase A/B/C 審議模板**，**而非 code-centric 的 Files & Changes / Strategy checklist**（meeting 是使用者驅動的審議 / 決策工作，不是 TDD loop，emit code-centric 計畫沒有意義）。meeting Diagnosis 的 Strategy 段落格式：
>
> ```markdown
> ### Strategy (meeting deliberation)
> **Phase A（議程）** — 本次要談的議題清單
> - {議題 1} / {議題 2} …
> **Phase B（決策點）** — 需要拍板的決策 + 候選選項（可列舉時用 AskUserQuestion render）
> - {決策點 1：候選 A / B / C} …
> **Phase C（行動項）** — 每個決策對應的 follow-up action + owner
> - [ ] {action item 1} …
> ```
>
> meeting 分支在 Step 3.5 complexity scoring **之前分流**（**複雜度評估前分流**）—— meeting issue **不進 Layer 1 / Layer V / Spectra（Layer 2+3）/ 硬閘 / Layer P**，不產生 Simple / Plan / Spectra complexity verdict（見 Step 3.5「評估順序」的 meeting 分支）。closing 語意也不同（decision→action mapping，無 `/idd-verify` TDD pass；見 idd-close）。

> **數學公式格式**：GitHub 支援 `$...$`（inline）和 `$$...$$`（display）math mode。
> 含底線的程式變數名（如 `mse_info`）**不放進 math mode** — KaTeX 無法可靠渲染底線跳脫。
> 改用混合寫法：數學部分用 `$R_I = J \cdot$`，變數名用 backtick code `` `mse_info` ``。
> 純數學符號（$\theta$, $\hat{d}_J$ 等）放 math mode 沒問題。

> **為什麼 comment 到 issue？** Diagnosis 是 issue 的一部分 — 三個月後回來看，issue 裡就有完整的「問題 → 診斷 → 解法」脈絡，不用翻對話紀錄。

> **原文引用格式**：所有逐字引用的原文（使用者對話、老師回饋、文件段落）**必須**使用 blockquote（`>`）格式，與分析/解讀在視覺上明確區分。

> **`### Residue` 是什麼（v2.64.0+, #103）**：Foresay §4.6 的 residue —— issue 的意圖裡*無法被 operationalize* 的那部分（它的 purpose / horizon）。**跟 Layer V vagueness 不同**：Layer V = issue *不清楚*；residue = issue *清楚*，但它的部分意圖（為什麼要這個、要放進什麼脈絡看）本來就接不進 function/argument。標出來，不靜默丟掉 —— 誠實的縮減 ≠ 假裝完整。**無殘留時必填 `(none)`**；空著等於沒判斷,違反「明確標記」的本意。

> **`### Conflict Class` 是什麼（v2.83.0+, #182）**：給 `idd-all` 的 multi-issue batch mode 消費的「實作時碰到的物理資源」分類（conflict-class discipline），五選一 —— `A_parallel_safe`（獨立檔案編輯、無共享 mutable 資源）/ `B_resource_serialize`（單寫者資源：DB lock、serial upload、external queue）/ `C_shared_module_coord`（共享 submodule / vendored dep）/ `D_diagnose_first`（scope 未明，須先讀）/ `E_verified_close`（已完成、只需 verify+close）。**判斷的是「碰到什麼資源」不是「issue 多難」**。`B`/`C` 的 justification **必須 named 出共享資源**，否則無法 audit（見 `references/parallel-orchestration.md` 的 Scoundrel/Lazy/Confused lens）。**Consumer 契約**：消費端若讀到的 Diagnosis 缺 `### Conflict Class` 或無法 parse，SHALL 預設為 `D_diagnose_first` 並 **surface 這個 fallback**（印出來），不得靜默、不得預設成 parallel class。完整 taxonomy + lane scheduling 見 [`references/parallel-orchestration.md`](../../references/parallel-orchestration.md)。

同時在對話中顯示 report，讓使用者可以即時確認。

### Step 3.4: Vagueness Pre-check (Layer V, v2.50.0+)

Diagnosis 完成、Step 3.5 Complexity Assessment 之前,評估 issue 的「需求清晰度」。如果模糊到無法可靠 routing,先讓 user 表態:澄清 / 照做 / 升級 Plan。

> **`type=meeting` short-circuit（round-2 verify HIGH fix — MUST）**：若 issue `type=meeting`，**跳過整個 Layer V（Step 3.4）**，不評 V1/V4、不觸發 vagueness gate，直接進 Step 3.5 走 meeting 分支。理由：Step 3.4 在 Step 3.5 **之前**執行 —— 若不在此短路，meeting issue 會先撞上 Layer V 的 AskUserQuestion（或 unattended 下被設 `Plan via Layer V`），Step 3.5 的 meeting-first 排序就形同虛設。meeting 的模糊性由 Phase A/B/C 議程本身釐清（#57：type=meeting self-clarifying），故 Layer V 對它是 dead weight。

**為何在 Step 3.5 之前**:Layer V 是 routing 決策的一階信號,放在 Step 3.5 之後等於 routing 已經做完才檢查 — 太晚。Layer 1 disqualifier 仍最優先(narrative / ad-hoc 強制 Simple,vagueness 不該推翻),所以 Step 3.4 在 Layer 1 之後、Layer 2/3/P 之前（**但 `type=meeting` 更優先，見上方 short-circuit**）。

> **procedure vs verdict-precedence（round-4 verify HIGH 澄清）**：Step 3.4（Layer V）在 procedural 上先於 Step 3.5 執行（先 score、必要時 prompt），但 canonical 7-step 是 **verdict precedence** —— 其中 Layer 1（step 2）優先於 Layer V（step 3）。兩者不衝突：Layer V 在 3.4 只是**預先 score / 記 audit**，真正套用其結果是在 Step 3.5 step 3；而 Step 3.5 step 2 的 Layer 1 若命中 → `Simple` 並**停止**，覆蓋任何 Layer V escalation（narrative 勝 vagueness）。換言之 3.4 是 pre-check，最終裁決順序仍是 Layer 1 先於 Layer V。

#### A. 載入 attribute-assessment 規則(必要)

```bash
RULE_PATH=".claude/rules/attribute-assessment.md"
if [ -f "$RULE_PATH" ]; then
  ANCHOR_SOURCE="$RULE_PATH"
else
  echo "⚠ Layer V: This repo has no project rule for attribute-assessment;using plugin built-in anchors"
  ANCHOR_SOURCE="plugin built-in (see plugins/issue-driven-dev/rules/sdd-integration.md Layer V section)"
fi
```

Anchors 載入後,AI 對 issue body 評 V1 + V4 兩個 score(每個 1–6),依 anchor 給的 example 校準。

#### B. Likert scoring (per-axis)

對 issue body(若 Step 3.6 已澄清過,用更新後的 body)評估:

- **V1 (vague WHAT)** — 「要做什麼」的清晰度
- **V4 (vague ACCEPTANCE)** — 「完成定義」的清晰度

每軸獨立評分 1–6,**不**用 keyword matching(brittle 且 cross-language drift)。Score + 一句話 reasoning(引具體證據:行號 / 引用 / 結構觀察 — 不可寫「感覺像 X」)。

V2(vague HOW)已被 Layer P "decision-heavy" 覆蓋,本步驟**不**評。
V3(vague SCOPE)由 IC_R011 sister sweep(Step 3.6)處理,本步驟**不**評。

#### C. Trigger 判斷

```
trigger = (V1 >= 4) OR (V4 >= 4)
max_score = max(V1, V4)
```

`trigger == false` → 跳過 D,直接進 E(audit trail untriggered)再進 Step 3.5。

#### D. Hybrid 3-option AskUserQuestion(僅在 trigger 時)

依 `max_score` 決定 default option(AskUserQuestion 第一選項):

| max_score | Default option       |
|-----------|----------------------|
| 4         | `proceed anyway`     |
| 5         | `clarify now`        |
| 6         | `escalate to Plan`   |

```
AskUserQuestion(
  question = "Layer V triggered (V1=$V1, V4=$V4). 模糊度 $max_score/6 — 怎麼處理?",
  options = [
    # 順序依 max_score 重排,把 default 放第一個
    {label: "clarify now",      description: "Claude 對 1-3 個不清楚的點 render 候選詮釋讓你挑（Foresay P1 — Read-Only for Humans;無法列舉的點 fallback 才用 free-text 問）→ append 到 issue body 'Clarification (added during diagnose)' 區塊 → 重跑 Layer V + Step 3.5"},
    {label: "proceed anyway",   description: "跳過 clarify,routing 進 Layer 2/3/P。trigger 事實寫入 audit trail"},
    {label: "escalate to Plan", description: "verdict 直接設 Plan via Layer V,跳過 Step 3.5。Routing 進 /idd-plan EnterPlanMode 對齊"}
  ]
)
```

#### D.1 Choice handlers

**沒有寫入權（#859）**：`## Clarification` 區塊寫進正文之前先跑下面的指令（`<AUDIT_FILE>`：先用 Write 工具把 Q／A 區塊寫進 repo 以外的暫存檔，內容不寫進指令）；不是 `sweep: write`（沒有那一行也算）時照 [`references/third-party-target.md`](../../references/third-party-target.md)〈sister sweep〉：不改正文，答案記在本機並用在這次 diagnose。

```bash
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" sweep --repo '<owner/repo>' --number '<N>' --name clarification.md --cwd '<CWD>' < '<AUDIT_FILE>'
```

**`clarify now`**:
1. AI 根據 V1 / V4 評分理由,挑出 1–3 個最不清楚的點。**對每個點套用 Choice-First Decision Rendering doctrine**（見 `MANIFESTO.md`「Choice-first decision rendering」/ spec capability `choice-first-decision-rendering`）—— 此處是該 doctrine 在 vagueness-clarification 情境的一個 instance,規則的 single source of truth 在 doctrine,本步不另立規則：
   - **可列舉** → 用 AskUserQuestion render 該點的候選詮釋（`1. X（推薦） 2. Y 3. Z`）。User *挑選*,不從白紙寫。
   - **無法列舉**（問題本質開放,AI 真的舉不出候選）→ fallback 才用 free-text 問,且須說明為何無法列舉（doctrine 的具名例外,不是預設）。
2. 把 user 的選擇 / 回答組合成 markdown 區塊:
   ```markdown
   ## Clarification (added during diagnose)

   **Q**: <question — 含 AI render 的候選清單,若有>
   **A**: <user 的選擇,或 free-text 回答>

   (repeat for each Q/A pair)
   ```
3. 用 `bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit $NUMBER --repo $GITHUB_REPO --body "$NEW_BODY" --scrub-attested "$SCRUB_LEVEL"`（#226）append 到 issue body(放在 `---` separator 上,Current Status 之前)。`$NEW_BODY` 由同一次呼叫裡剛讀到的正文組成,讀不到就不寫（[append-vs-modify §3](../../rules/append-vs-modify.md#3-audit-block-append)）
4. **重跑 Step 3.4**(Layer V 用更新後的 body 重新評分;若仍 trigger 再問,但循環不超過 2 次)+ Step 3.5

**`proceed anyway`**:
- 不澄清,不修 issue body
- Audit trail entry(見 E)記 `Layer V triggered (V1=N V4=M), user opted to proceed`
- 進 Step 3.5 Layer 2/3/P 評估

**`escalate to Plan`**:
- 直接設 verdict = `Plan via Layer V`(會被 Step 3.5 的 verdict format 採納)
- 跳過 Step 3.5 Layer 2/3/P 評估
- Routing 直接進 `/idd-plan` 走 EnterPlanMode approval gate

#### E. Audit trail PATCH(無論是否 trigger 都要寫)

把 Step 3.4 結果 append 到剛 post 的 Diagnosis comment:

```bash
COMMENT_ID=<剛 post 的 comment id>
# 看 gh 的結束碼，不看內容：讀取失敗時 stdout 可能是錯誤的 JSON，接上 audit 寫回去就把整份 Diagnosis 蓋掉（#833）。
CURRENT_BODY=$(gh api "/repos/$GITHUB_REPO/issues/comments/$COMMENT_ID" --jq '.body // ""') \
  || { echo "✗ audit 沒有寫進 Diagnosis comment：讀不到原本的留言（原因見上），留言沒有動" >&2; exit 1; }

# Trigger case
if [ "$trigger" = "true" ]; then
  AUDIT_BLOCK="
### Vagueness Pre-check

- **V1**: $V1 — $V1_REASONING
- **V4**: $V4 — $V4_REASONING
- **Triggered**: yes (max=$max_score)
- **User choice**: $USER_CHOICE
- **Effect**: $EFFECT_DESCRIPTION
"
else
  AUDIT_BLOCK="
### Vagueness Pre-check

- **V1**: $V1 — $V1_REASONING
- **V4**: $V4 — $V4_REASONING
- **Triggered**: no — both axes ≤ 3
"
fi

NEW_BODY="${CURRENT_BODY}${AUDIT_BLOCK}"
# （#483）comment 的改寫也經 gh-egress.sh（edit-comment 只收 --body-file）；$SCRUB_LEVEL 同貼 Diagnosis 的那一次。
# 留言原本就有的 @login 貼出時驗證過，照樣列入
PATCH_BODY=$(mktemp "${TMPDIR:-/tmp}/idd-diagnose-patch-XXXXXX") && printf '%s' "$CURRENT_BODY" > "$PATCH_BODY" \
  && KNOWN=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-edit-helper.py" existing-mentions "$PATCH_BODY") && printf '%s' "$NEW_BODY" > "$PATCH_BODY" \
  && bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit-comment "$COMMENT_ID" --repo "$GITHUB_REPO" --body-file "$PATCH_BODY" --scrub-attested "$SCRUB_LEVEL" ${KNOWN:+--mention-attested="$KNOWN"} >/dev/null
PATCH_RC=$?; rm -f "${PATCH_BODY:-}"
[ "$PATCH_RC" -eq 0 ] || { echo "✗ audit 沒有寫進 Diagnosis comment（結束碼 ${PATCH_RC}）" >&2; exit "$PATCH_RC"; }
```

結束碼不是 0 時 Diagnosis 沒有動：整段重跑一次；還是失敗就把那一行 `✗` 寫進回報，diagnose 照常往下（unattended 也一樣，不停下）。

#### F. `idd-all` Unattended mode

當 idd-diagnose 在 `idd-all` UNATTENDED MODE directive 下執行(透過 args 偵測),Step 3.4 仍評分 + 寫 audit trail,但**不**跳 AskUserQuestion。自動 apply `proceed anyway`,audit trail 寫:

```
[Layer V: V1=$V1 V4=$V4, clarify-default skipped under unattended mode, defaulting to proceed]
```

**結構化 deferred record（#120）**：unattended 下若 Layer V **有觸發**（`max(V1,V4) ≥ 4`），除上面 audit 行外，**必須**在 Diagnosis comment 的 Vagueness Pre-check audit block 之後 append 一段結構化記錄。reason literal 引自 [Reason pattern registry](../../rules/append-vs-modify.md#reason-pattern-registry)（strict literal `unattended-auto-Step-3.4-layerV-deferred`，dot-escaped regex `unattended-auto-Step-3\.4-layerV-deferred`）:

```markdown
#### Layer V Deferred Record

- **Reason**: unattended-auto-Step-3.4-layerV-deferred
- **V1**: $V1 — $V1_REASONING
- **V4**: $V4 — $V4_REASONING
- **Catch-up**: /idd-clarify #$NUMBER — 人回場後重走 clarify，或確認 proceed 判斷正確後 dismiss
```

`/idd-all` Phase 6 會掃 Diagnosis comments、把這些 record 聚合到 final report 的「## Action items (require human review)」（與 #137 的 Step-4.6 機制 isomorphic — 同 registry、同聚合出口）。**attended 行為零改動**：AskUserQuestion 路徑（A–E）不寫此 record；Layer V 未觸發（兩軸 ≤ 3）時 unattended 也不寫（non-noisy）。

跟 Plan tier 在 unattended mode 同樣被降級的設計一致(user 不在現場,沒法 review prompt;實際降級成什麼見 `skills/idd-all/SKILL.md` 的 dispatch table)。User 後續 review final report 仍能看到 audit trail 上的 trigger 記錄 + deferred record,可以手動重 route。

### Step 3.5: Complexity Assessment (3-tier: Simple / Plan / Spectra)

Diagnosis 完成 + Step 3.4 Vagueness Pre-check 結束後（`type=meeting` 已在 Step 3.4 短路，直接落到本 step 的 meeting 分支），依 meeting-first 7-step routing 判定 Complexity。**Default = Simple。** 完整邏輯見 [`rules/sdd-integration.md`](../../rules/sdd-integration.md)。

> **v2.36.0+ rename**：原本是二元 `Simple` / `SDD-warranted`，現在是三層 `Simple` / `Plan` / `Spectra`。`SDD-warranted` 是 `Spectra` 的 backward-compat alias（既有 issue 不需重寫）。Plan 是新增的中間層，覆蓋「想先想清楚再動手，但沒到要寫 spec contract」的常見場景。
>
> **v2.50.0+ Layer V**：Step 3.4 Vagueness Pre-check 在 Layer 1 之後、Layer 2 之前評估「需求清晰度」。若 user 在 Step 3.4 選 `escalate to Plan`，verdict 直接設 `Plan via Layer V`,本 step 跳過 Layer 2/3/P 評估。

#### 評估順序（統一 routing，必須照此順序）

**canonical routing 序列（#129 × #57 耦合收斂；meeting-first，忠實 7 步）**：**(1) type=meeting → (2) Layer 1 → (3) Layer V → (4) Spectra（Layer 2+3）→ (5) #129 硬閘 → (6) Layer P → (7) Simple 預設**（此序列與下方 operational list 一一對應，不省略任何 gate —— round-2 verify HIGH-5 fix：舊「5-stage」摘要漏列 Spectra 造成歧義）。**`type=meeting` 最優先分流**：type 是 issue 的確定性欄位，先於任何內容啟發式判定 —— 否則 meeting 的 Phase A/B/C 審議內容會被 Layer 1 的 narrative disqualifier 誤判成 Simple 而攔截（#57 裁決；round-1 verify HIGH-2 fix）。硬閘只作用於**非 meeting 的 code-centric issue**，兩者不對同一 issue 同時給出衝突 verdict。

1. **`type=meeting`** → 走 meeting Strategy（Phase A/B/C 審議模板，複雜度評估前分流）→ **本 step 結束**，**不進 Layer 1 / Layer V / Spectra（Layer 2+3）/ 硬閘 / Layer P**，不產生 Simple / Plan / Spectra complexity verdict（見 Step 3「meeting-adapted Diagnosis」）。meeting **刻意跳過 Layer V** vagueness pre-check —— 審議 issue 的模糊性由 Phase A/B/C 議程本身釐清（#57 裁決：type=meeting self-clarifying）
2. **Layer 1 disqualifiers** 任一命中 → `Simple`，停止
3. **Layer V (Step 3.4)** Vagueness 已在 Step 3.4 處理:
   - User 選 `escalate to Plan` → verdict = `Plan via Layer V`,**本 step 結束**
   - User 選 `clarify now` → 已重跑 Layer V + 進到本 step
   - User 選 `proceed anyway` 或 V≤3 → 繼續以下評估
4. **Layer 2 + Layer 3** 都命中 → `Spectra`（published API contract；優先於硬閘 / Layer P）
5. **#129 硬閘（Hard Gate，MUST-trigger）** 命中 → `Plan`（config `sdd_bias: high` 時 → `Spectra`，#252；疊加於 Layer P 之上，只升級不反轉）
6. **Layer P** 任一命中 → `Plan`
7. 否則 → `Simple`（default）

#### Layer 1: Simple-required disqualifiers（任一命中 → 強制 Simple）

- 主要 deliverable 是 narrative / prose（摘要改寫、論文段落、報告、closing summary、wording polish、translation）
- 主要 deliverable 是 ad-hoc analysis script（一次性 R/Python/Julia 分析,腳本本身不會被別 caller 呼叫;產出 tables/figures/reports 給人看）
- 主要 deliverable 是更新既有 prose 但不改 behavior（typo、wording cleanup、文件 restructure）
- Multi-file 但每個檔案 independent（parallel doc updates、parallel script tweaks;檔案數不是 routing 信號）

任一命中 → 直接判 Simple，**完全跳過** Layer 2 / Layer P。**Plan / Spectra 對 fluid narrative / one-shot analysis 是 dead weight。**

#### Spectra（Layer 2 + Layer 3，兩者皆需）

`Spectra` 保留給「**為 future callers 產出 frozen contract**」的改動。

**Layer 2: Necessary condition**

- 改動會對外暴露 published API / protocol / skill / tool surface 給 future callers（function、MCP tool、plugin skill、agent、public Swift API、REST endpoint、OOXML element handler 等），**且** abstraction 的 behavior contract 應該為這些 callers 寫成 documented spec

未命中 Layer 2 → **不走 Spectra**，掉到 Layer P（Plan）評估。

**Layer 3: Spectra confirmation signals（至少一個命中，加在 Layer 2 之上）**

- 修改既有 published spec 的 normative behavior（MUST/SHALL clause changes,影響 downstream maintainers）
- 影響 2+ 既有 specs 需要 consistency-checking（cross-spec impact,需要協調更新）
- Architectural decision with long-term maintenance implications（不是 method-level choice,是會被 future engineers 繼承的結構性決定）

**Plan-Spectra 分界**：「published API/protocol 給 future callers」就是 line。內部 refactor 5 個檔案 → Plan；加新 MCP tool / plugin skill / public API → Spectra。

#### Hard Gate（硬閘，MUST-trigger，疊加於 Layer P 之上）

在 Layer P 之上先評一層 **MUST-trigger 硬閘**。`/idd-diagnose` 在 implementation 之前跑、**沒有實際 diff** 可 grep，故硬閘觸發是 AI 對「本 issue 預期改動範圍」的**估計**（依 `attribute-assessment` 紀律揭露理由 + 具體錨點，audit line 見下方 Step 3.5 尾），不是 diff-time 機械比對。

判準（OR，任一命中 → 強制 `Plan`）：

1. **單一概念散佈 ≥ 5 檔** — 門檻 **N = 5**（保守以保護 Simple 預設；3 = 激進、5 = 保守；N 是本設計唯一可調旋鈕）。**判準是「同一 conceptual 改動散佈到 ≥ 5 檔」，不是純檔數**：genuinely 各自獨立、無共享概念的多檔（parallel doc updates / 各自獨立的 script tweaks）由 Layer 1「Multi-file but each file independent」保持 Simple、**不**觸發硬閘（round-1 verify HIGH-7 fix —— 消解硬閘 vs Layer 1 的矛盾）。取 5 而非 3：impl + test + doc 這類合法小改常觸及 3 檔，門檻設 3 會過度觸發；5 檔才是「單一概念散佈多處」的可靠訊號（對齊 #44/#47 failure class —— CR/PTSR/PCQ 三量表共用一個 scoring helper 即是「散佈的單一概念」，非獨立多檔）。
2. **動到 shared abstraction** — 被 **≥ 2 個其他檔案** 引用的 data structure / helper interface / constants set。以「issue 描述 + 對現有程式碼的引用查找」估計某待改符號的跨檔 caller 數；≥ 2 → 命中。**shared abstraction 命中時，產出的 Plan 必涵蓋 family-wide 影響** —— 列舉該抽象的所有已知 call site / family member 為 in-scope（填入 `/idd-plan` 的 `Family-wide scope` 小節），而非只覆蓋觸發當下那個檔案（#44 教訓：miss 不在沒開 Plan，而在 Plan 只覆蓋一個量表、漏了同 family 的 sibling）。

硬閘**只升級、不反轉** Simple 預設 —— 命中 → 強制 `Plan`；硬閘未命中 → **落回 Layer P** + Simple 預設（既有行為不變）。硬閘是「加法」不是「換底」：把大型多檔 / 共用抽象改動從 Simple 拉升到 Plan，但不把小改也拖進 plan-mode approval gate（**替代方案「反轉為 Default-Plan」已被使用者否決** —— over-trigger 成本高於 under-plan 殘餘風險）。硬閘只作用於**非 meeting 的 code-centric issue**（Layer 1 已把 narrative / 各自獨立的 multi-file 改動強制 Simple、不會進到這裡）。

**硬閘出口的 config 開關 `sdd_bias`（#252）**：硬閘**命中後**升級到哪一 tier 由 walk-up IDD config 的選填欄位 `sdd_bias` 決定（schema 與 trade-off 見 [`references/config-protocol.md`](../../references/config-protocol.md)）：缺席或 `"default"` → `Plan`（既有行為，逐 byte 不變）；`"high"` → `Spectra`，verdict 行寫 `Spectra via hard-gate (sdd_bias)`（` via ` 後綴沿 v2.50 慣例，下游 phase parser 一律剝除 ` via ` 之後的內容）；其他任何值 → **視同 `default`**、靜默降級（absent-safe：不 abort、不加警告噪音）。開關**只作用於硬閘出口** —— 不放寬 Layer 2 的 Spectra 資格、不動 Layer P 與 Simple 預設；硬閘未命中時本欄位零效果。

**Audit line（揭露估計，與 Layer V 同等 audit trail）**：硬閘評估後於 Diagnosis comment 印**一行** `Hard-gate: <triggered|not triggered> — <reason with anchors>`，與 Step 3.4 的 Layer V audit line 並列。reason 必引**具體錨點**（估計的檔名 / 符號名），不是 style words。命中 → `Hard-gate: triggered — <列出估計觸及的模組 + shared helper>`；未命中 → `Hard-gate: not triggered — <reason>`。**訊號不足**（issue 描述太稀、無法估計檔數或 caller 數）→ 硬閘**不觸發**（fail-open 回 Layer P + Simple 預設），該行寫 `Hard-gate: not triggered — insufficient signal`。理由：硬閘是「加保護」，訊號不足時不應誤升級；漏升級由既有 Layer P 兜底。

#### Plan（Layer P，至少一個命中）

如果 Layer 1 沒命中、Layer 2 沒滿足 Spectra、硬閘也沒命中，評估 Plan signals：

- **2+ 檔案有順序依賴** — 檔案 A 的改動影響檔案 B 必須怎麼改，無法 parallel edit
- **Strategy 有 5+ ordered steps** — sequential 複雜度，受惠於 explicit checkpoint
- **Decision-heavy with 2+ valid approaches** — diagnosis 列出 2+ 實作策略，選哪個會影響 code shape（例如 regex splice vs DOM walker、optimistic-locking vs pessimistic、batch vs streaming）
- **觸及 risk-sensitive 邊界** — concurrency、migrations、backward-compat shims、security-critical paths、save-durability、ordering semantics、atomic operations、irreversible side effects
- **Cross-file refactor 但無 external contract change** — 抽 shared logic 成 helper、拆 god-function、rename internal API used by ≥3 callers

任一命中 → `Plan`。Plan path 在 diagnosis 和 TDD execution 之間插入 `EnterPlanMode` approval gate — user 在 plan-mode UI 看 Implementation Plan，approve 或修改後再進 implementation。

#### Simple（default，沒命中以上任何條件）

- Bug fix with clear root cause + self-contained fix
- 單檔案 change
- 跟既有 pattern 走（例如加上第 N 個已知 visitor instance）
- Cross-file research analysis（R/Python script + outputs + docs + abstract）
- Narrative revision
- Ad-hoc one-shot analysis where script is the deliverable
- Multi-step workflow with no shared abstraction

#### Verdict 寫入 Diagnosis Report

把判定結果寫進 Diagnosis Report 的 `### Complexity` 區段。格式：

```
### Complexity
{Simple / Plan / Spectra / SDD-warranted}

{對 Simple：列出哪個 Layer 1 命中、或 Layer 2/P 都沒命中的說明}
{對 Plan：列出觸發的 Layer P 信號}
{對 Spectra：列出 Layer 2 + Layer 3 觸發項}
```

##### 寫法：tier 寫清楚、延期貼 label（#298 → #316，第 2 輪修訂）

**第一個非空行必須以四個 tier 之一開頭** —— `Simple` / `Plan` / `Spectra` / `SDD-warranted`（`Spectra` 的 backward-compat alias）。開頭那個字就是 consumer 讀到的 tier；**其後的同行理由、括號說明、markdown 裝飾、` via <來源>` provenance 後綴（`Plan via Layer V`、`Spectra via hard-gate (sdd_bias)`）皆為合法**，consumer 不會因此拒絕。本 repo 159 筆真實 diagnosis 有 71.7% 不是裸 tier —— 那是常態寫法，不是違規；第 1 輪曾把它們宣告為「封閉值域外」而全數擋下（PR #318 verify CRITICAL-2，66 筆本該路由的 issue 變 hard abort），已撤回。

**延期意圖不要寫進這個欄位，改貼 `parking-lot` label。** consumer 會對整行掃 `when triggered` / `parking lot` / `deferred` / `暫緩` 這組保守語彙，命中即以 `complexity-deferral-marker` 擋下 —— 這是為 159 筆歷史語料留的安全網（9 筆命中、0 誤報），不是給新 diagnosis 用的表達方式；漏抓時 label 是兜底，誤抓則是對可動 issue 的 hard stop，所以語彙刻意保守。理由是生命週期不同：Diagnosis comment 是 **append-only** 審計軌跡（見 [`rules/append-vs-modify.md`](../../rules/append-vs-modify.md)），而「是否 parked」**會變**（trigger 成立就該解除）；把可變狀態凍進不可變的 artifact 正是 #298 診斷出的根因。要表達「這件事先擱著」：tier 照常寫、然後貼 label；park 的理由與 trigger 條件寫在 issue body（`idd-list --parked` 會把它印出來，#310）。

**本 skill SHALL NOT 對**正在診斷的該 issue**貼、移除或推導 `parking-lot` label。** 該 label 是**人的裁決**，且可以在 diagnosis 寫完**之後**才下。（範圍限定：Step 3.6 的 IC_R011 checkpoint 對**新 filed 的 sister issue** 依 user 在 AskUserQuestion 選的 (b)/(c) 分類貼 `parking-lot`，那是人的分類裁決落在另一張 issue 上，不在本禁令內 —— 但要知道那個 label 現在是 gate 的一級訊號，貼了就等於把新 issue 直接 park。）實測 2026-08-10 的 11 筆 diagnosed issue，限定詞與 label 一致的只有 5 筆：`#37` 的 comment 是 `**Spectra**` 而 label 由人事後貼上；`#131` / `#200` 則有限定詞卻無 label。兩者不是同一件事的兩種寫法 —— 由 producer 從限定詞推導 label，等於取消「人可以事後 park 一個 tier 明確的 issue」這條路徑。

> 完整契約（抽取規則、exit code、五值 reason 值域、consumer 端的保守處置與 surface 規定、159 筆 corpus 回歸）見 [`references/actionability-gate.md`](../../references/actionability-gate.md)。

#### 各 verdict 的 Next Step

| Verdict | Next Step | Flow |
|---------|-----------|------|
| `Simple` | `/idd-implement #NNN` | diagnose → implement（輕量 propose → apply → 封存，#480）→ verify → close |
| `Plan` | `/idd-plan #NNN` | diagnose → plan（EnterPlanMode 審查 Implementation Plan → 使用者 approve via ExitPlanMode）→ implement（propose → apply → 封存）→ verify → close |
| `Spectra` (default) | `/spectra-discuss` | diagnose → spec preflight → discuss → propose → apply → 封存 → verify → close |
| `Spectra` (opt-out) | `/spectra-propose` | diagnose → spec preflight → propose → apply → 封存 → verify → close（僅當 ALL opt-out conditions 成立） |
| `meeting`（**type 分流，非 complexity verdict** —— 在 Step 3.5 最優先分支、不經複雜度評分） | `/idd-plan #NNN`（meeting-adapted plan） | diagnose（Phase A/B/C Strategy）→ plan（meeting Plan body：議程 → 決策點 → 行動項；**不** chain to `/idd-implement`）→ close（decision→action mapping + meeting-specific gate，無 `/idd-verify` TDD pass） |

> **Spectra tier 的追蹤 hand-off（#300，綁定）**：verdict 為 `Spectra` 時，diagnose **必須**在 report 的下一步區塊印出以下幾行，否則該 issue 會在 diagnose 之後失去追蹤：
>
> ```
> → 先照 references/spec-wrapper.md 第 1 步跑 spec preflight（ready 才往下；third-party 改走 /idd-implement；其餘停下）
> → /spectra-discuss   （或依 opt-out 條件走 /spectra-propose）
> ⚠ Spectra 路徑不產生任何 phase-bearing comment，所以 apply 之後跟 Claude 說「#N 做完了」，由 Claude：
>    照 references/spec-wrapper.md 第 5、6 步收尾（spectra-verify → 封存 → commit → links／archived），
>    貼一則帶標記與 **Spec**: 行的 Implementation Complete，再自己呼叫 idd-update，args 帶
>    #N --tasks-file openspec/changes/archive/<日期>-<change-name>/tasks.md
> ```
>
> **為什麼需要這一行**：`idd-update` 的 phase 推斷靠掃 comment 標題（`## Diagnosis` / `## Implementation Plan` / `## Implementation Complete` / `## Verify` / `## Closing Summary`），而 `/spectra-discuss`、`/spectra-propose`、`/spectra-apply` **一則都不產生** —— 進度記在 `openspec/changes/<name>/tasks.md`，那個檔案 IDD 看不到。於是 phase 凍在 `diagnosed`，而 `idd-close` 的 authoritative-source 解析會一路 fallback 到第 3 層，掃到 **Diagnosis 的 Strategy checklist** —— 一份 pre-implementation 清單，實作做完了它也還是全未打勾。
>
> 方向不對稱且其中一邊是安靜的：gate 讀到「全未完成」會擋下 close（假陰性，看得見、會被抱怨）；但若 Strategy 清單當初就寫得少或被打過勾，gate 會**對一份與實際實作無關的清單放行**（假陽性，沒人會發現）。
>
> `--tasks-file` 本來就是為此設計的（`idd-update` 自己寫著「為走非 `idd-implement` 路徑的 issue 補上 authoritative source」），但在本次修正之前**沒有任何地方會告訴走 Spectra 的人要用它**。這是最小改動的一版；把 spectra 目錄佈局寫進 IDD 的自動偵測方案刻意不採用，因為那會把外部工具的結構知識焊進來，與 `--tasks-file` 不從慣例組路徑的設計相衝。

> **Pre-implementation staging hand-off（#111，非綁定）**：verdict 為 `Plan` 或 `Spectra`（design-heavy）時，diagnose 在 report 印一行非綁定 pointer —— `→ 建議 pre-implementation staging: superpowers:brainstorming`（先 brainstorm 對齊方向再進 plan / propose）。這是**非綁定建議**：IDD 自身**不** invoke `superpowers:brainstorming`，使用者自行決定是否跟進（見 README「IDD ↔ superpowers stage mapping」）。

> **為什麼 discuss 是 Spectra default?** AI 常常高估 diagnosis 的完整度。一份看起來詳盡的 diagnosis 可能仍留下關鍵的未決項:命名、範圍邊界、多個合理方案中該選哪個、新產物要放哪裡。直接跳到 `spectra-propose` 會產生建立在未確認假設之上的 proposal。`spectra-discuss` 是對齊的 safety net — 強制把假設列出、讓使用者修正。跳過它應該是例外,不是預設。
>
> **何時可 opt-out 跳過 discuss?** 當且僅當以下**全部**成立:使用者已在 issue body 或 diagnosis 對話中明確選定方向、無命名/範圍/trade-off 的 open questions、Strategy 沒有未決項、遵循既有 pattern 無新抽象。任一不成立,保留 discuss。
>
> **為什麼 Plan 用 EnterPlanMode?** Plan tier 的價值是「approval checkpoint before any tool that modifies state」。Claude Plan Mode 是這個約束的 first-class API — `EnterPlanMode` 鎖到 read-only tool set，user 必須對呈現的 plan 點 approve（透過 `ExitPlanMode`）才能繼續。比 AskUserQuestion 更強約束（後者只是 yes/no 確認，agent 仍可以「忘了」就動手）。

> **核心原則**：不是所有 issue 都需要 Plan / Spectra，但所有 Plan / Spectra 都值得有一個 issue。三層都是 IDD 的 special case — issue 始終是工作的入口和出口。
>
> **Anti-pattern: 三層 over-trigger**：
> - Spectra over-trigger：cross-file refactor 沒對外暴露 API → 應該 Plan，不是 Spectra
> - Plan over-trigger：clear root cause 單檔 fix → 應該 Simple，不是 Plan
> - Simple under-served：che-word-mcp#104 P1 sub-bug — diagnosis 漏了 rawXML-shadowing case，approval gate 會抓到 → 應該 Plan

### Step 3.6: Sister Concern Surfacing (v2.47.0+, kiki830621/ai_martech_global_scripts#528;v2.72.0+ default-flip #148)

**Per IC_R011 follow-up filing checkpoint** (per IC_R011 — see [`references/ic-r011-checkpoint.md`](../../references/ic-r011-checkpoint.md))。

**Trigger condition**: 在 Step 4 (確認 + Routing) 前，re-read the just-posted Diagnosis comment + session log from Step 1 (Read Issue) for sister-concern markers (deliberation-moment surfacing per canonical §6 — Diagnosis Strategy section often surfaces tangential concerns)。Empty list 是合法結果，但 step 本身不可省略。

**Per-step deviation**:

- **Diagnosis-specific heuristic** (in addition to canonical §2 trigger categories): scan the just-posted Diagnosis content for sister-pattern markers — 「也有」 / 「same pattern」 / 「related」 / 「另外」 / 「sister」 / 「likewise affects」 — referencing files / functions / scenarios beyond the current issue scope. Also surface "this won't solve X" disclaimers in Strategy section + adjacent code quality issues (TODOs / FIXMEs / drift) encountered during root-cause analysis.
- **Source footer literal** (per canonical §7.2): `**Source**: surfaced during /idd-diagnose #N sister concern surfacing (Step 3.6)`
- **Issue title suffix**: `(sister concern from #$NNN)` — distinguishes diagnose-surfaced from other sites' suffixes (e.g. plan: "mid-plan tangential", verify: "follow-up finding")
- **Chain manifest write** (per [`references/spawn-manifest.md`](../../references/spawn-manifest.md), v2.55+ #44 / v2.60+ #46 schema v2): when filing a candidate, classify `spawn_kind` (`sister-concern` for same-root-cause-different-file vs `upstream-tracking` for cross-cutting), then run this block with `SPAWN_KIND` set to the kind you chose, in the same call (unset, the script refuses it and nothing is recorded; no manifest is exit 0: nothing happens outside a chain; any other exit prints one line and the step goes on, #812):

  ```bash
  ROOT_ID_FOR_MANIFEST="${IDD_CHAIN_CURRENT_ROOT_ID:-${NNN:-}}"
  if [ -n "$ROOT_ID_FOR_MANIFEST" ]; then
    bash "${CLAUDE_PLUGIN_ROOT}/scripts/manifest-append.sh" \
      "$REPO_ROOT" "$NEW_ISSUE" "idd-diagnose" "Step 3.6 sister concerns" \
      "${SPAWN_KIND:-}" "$item_same_file" "$item_same_skill" "$item_title" "$ROOT_ID_FOR_MANIFEST" \
      || echo "⚠ spawn manifest: #$NEW_ISSUE was not recorded (manifest-append.sh exit $?, its message is above)" >&2
  fi
  ```

**沒有寫入權（#859）**：開任何 issue 之前先跑（`<AUDIT_FILE>`：先用 Write 工具把稽核區塊寫進 repo 以外的暫存檔，內容不寫進指令；沒有候選就用 `/dev/null`）；不是 `sweep: write`（沒有那一行也算）時照 [`references/third-party-target.md`](../../references/third-party-target.md)〈sister sweep〉：不開、Diagnosis comment 不加區塊，候選列在本 skill 的輸出。

```bash
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" sweep --repo '<owner/repo>' --number '<N>' --name sister-concerns.md --cwd '<CWD>' < '<AUDIT_FILE>'
```

**Audit trail target**: `### Sister Concerns Filed (mid-diagnose)` section (since v2.47.0; the heading itself carries no version or issue number, canonical §4.1) appended to the Diagnosis comment (Step 3 已 post) via `gh api PATCH /repos/$GITHUB_REPO/issues/comments/$COMMENT_ID`. Audit line formats per canonical §4.2. **`(category: audit-block-append, scope: "### Sister Concerns Filed")` per [`rules/append-vs-modify.md`](../../rules/append-vs-modify.md)** — adds new audit block to named section without modifying existing Diagnosis prose.

**Default behavior (v2.72.0+)**: File by default per canonical §1.1. Skip path requires per-candidate 3-category taxonomy per §1.4 ((a) unactionable / (b) infeasible / (c) blocked-on-external). Legacy 3-option ask preserved only under `AI_LOW_BAR_ISSUE_FILING=false` env var or `# Disable IC_R011` repo CLAUDE.md flag (per §5 escape hatches). **Unattended mode by itself does not skip**: an unattended run (`/idd-all`, `/loop`) files by default, because the default file path asks nothing. It falls back to implicit (a) skip **only when one of those two bypasses is also set** (§5.4), and then the audit line is `Skipped (unattended mode + AI_LOW_BAR_ISSUE_FILING=false → implicit (a) skip)`. Do not write "none — unattended mode, implicit skip" when no bypass is set: that drops the sister concerns on a basis §5.4 does not give (#367).

> **Why is this SHALL not SHOULD?** Diagnosis is a **deliberation moment** (per canonical eligibility criteria §6) — Strategy authoring is when sister concerns naturally surface. Closing tier (`#527` Step 3.5) is SHOULD because it's an after-the-fact text scan;diagnosis is a creative + analytical authoring moment where the mention is fresh + actionable.

### Step 3.7: Agent Routing Recommendation (v2.38.0+, optional)

If `idd-route` is installed (`command -v idd-route`), call it for an agent recommendation based on observed track record + the static heuristic fallback. The recommendation is informational — user accepts or overrides during Step 4 routing. **Skip silently if binary missing.**

Put the three values of this diagnosis in place of the placeholders first, and keep the single quotes (a `'` in a value becomes `'\''`). The signals are words of the controlled vocabulary in the idd-route plugin's `references/signal-vocabulary.md`, for example `explicit_acceptance`, `single_handler`, `sibling_sweep_needed`, `design_negotiation`, `cross_repo`, `breaking_change`, `requires_changelog`, `public_api`, `hot_context`.

```bash
# >>> route-recommend
COMPLEXITY='<tier>'        # the first line under ### Complexity of this diagnosis
SCOPE_LOC='<lines>'        # how many lines the Strategy will change, a rough estimate in digits
SIGNALS='<signal,signal>'  # the signals that apply, separated by commas; nothing between the quotes when none does

if command -v idd-route &>/dev/null; then
  REPO_PATH=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
  STATS="$REPO_PATH/.claude/.idd/routing-stats.jsonl"
  GLOBAL="$HOME/.cache/idd-route/stats.jsonl"

  # The reader of the gate takes the tier out of the line; SDD-warranted is the former name of Spectra.
  TIER=$(. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/actionability.sh" &&
    idd_parse_complexity "$(printf '### Complexity\n%s\n' "$COMPLEXITY")" 2>/dev/null) || TIER=""
  [ "$TIER" != SDD-warranted ] || TIER=Spectra
  SIGNALS=$(printf '%s\n' "$SIGNALS" | sed 's/ *, */,/g')

  if [ ! -r "${CLAUDE_PLUGIN_ROOT}/scripts/lib/actionability.sh" ]; then
    echo "→ idd-route recommend: not called: scripts/lib/actionability.sh of this plugin cannot be read"
  elif [ -z "$TIER" ]; then
    echo "→ idd-route recommend: not called: COMPLEXITY gives no tier (Simple, Plan or Spectra)"
  elif ! [[ "$SCOPE_LOC" =~ ^[0-9]+$ ]]; then
    echo "→ idd-route recommend: not called: SCOPE_LOC is not a whole number"
  elif ! [[ "$SIGNALS" =~ ^([a-z][a-z0-9_]*(,[a-z][a-z0-9_]*)*)?$ ]]; then
    echo "→ idd-route recommend: not called: SIGNALS is not a list of signal words separated by commas"
  else
    # The agents recorded so far, so a new model is a candidate from its first record (#950).
    CANDIDATES=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/route-candidates.py" "$STATS" "$GLOBAL") || CANDIDATES="codex-xhigh,claude"

    idd-route recommend \
      --stats-file "$STATS" \
      --global-stats-file "$GLOBAL" \
      --complexity "$TIER" \
      --scope-loc-estimate "$SCOPE_LOC" \
      --signals "$SIGNALS" \
      --candidates "$CANDIDATES"
    echo "→ idd-route recommend: exit $? (0: from recorded rounds, 3: from the static rules, other: no recommendation)"
  fi
fi
# <<< route-recommend
```

The block ends with one line, `→ idd-route recommend: …`:

- `exit 0`: append the section below to the diagnosis comment, from the JSON above that line.
- `exit 3`: the same without the line `**Expected**`: the static rules have no recorded rounds to expect anything from.
- `not called: …` because the diagnosis itself has no tier (a meeting) or puts the work off (`Simple when triggered`): no section, and do not change the Complexity. Go on with the diagnosis.
- `not called: … cannot be read`: the installation of this plugin is incomplete, and the values are not the reason: no section, and do not change the Complexity. Tell the user the line, and go on with the diagnosis.
- `not called: …` for another reason: a value was not filled in or has the wrong shape. Correct the one it names and run the block again.
- any other exit: no section. Tell the user the message above the line, and go on with the diagnosis.

```markdown
### Recommended Agent: <recommended>
**Confidence**: <confidence>  (0.0-1.0; lower = less data, take with grain of salt)
**Data source**: <data_source>  (per_repo / global / static_heuristic)
**Expected**: <round_trips> avg round trips, <blocking> avg blocking, <merge_rate × 100>% merge rate
**Reasoning**: <reasoning>

**Compare**:
| Agent | N | Avg RT | Avg blocking | Merge% | Score |
|-------|---|--------|-------------|--------|-------|
| codex-xhigh | 8 | 1.0 | 0.2 | 87% | 0.73 |
| claude-<model A> | 5 | 2.5 | 1.5 | 100% | 0.16 |
| claude-<model B> | 1 | — | — | — | insufficient_data |
```

Full integration contract: [`references/agent-routing.md`](../../references/agent-routing.md).

### Step 3.8: Proposed Corrections（#351）

**觸發**：本次診斷證明 issue body 或既有 comment（含先前的 Diagnosis）**已發表**的敘述是錯的（例：body 寫錯 bug 所在檔案）。沒有就略過，不加空 block。

以 Step 3.6 同樣方式附加到本次 Diagnosis comment（`(category: audit-block-append, scope: "### Proposed Corrections")`），一項一列：

```markdown
### Proposed Corrections
| # | Target | Section | 錯在哪 | Command |
|---|--------|---------|--------|---------|
| 1 | issue:42 | ## Problem | bug 位置寫錯，root cause 在 `b.py` | `/idd-edit issue:42 --correct --section '## Problem' --body-file '<執行時建的檔>'` |
```

- comment 目標寫 `comment:<id>`（數字 REST id，即 URL 的 `#issuecomment-` 後綴），配 `--scope whole-comment`（Section 那一格寫 `（整則）`，#377）或 `--section`；issue body 只能 `--section`。替換內容附在表下 `<details>`，使用者選了執行才寫進用 `mktemp -d "$HOME/.cache/idd/writeback/XXXXXX"` 建的新目錄（見下方 attended 那一點），`--body-file` 指向它；不放 `$VERIFY_DIR` 或 `$TMPDIR`（那是這一輪的暫存，使用者決定執行時可能已被清掉；sandbox 內外看到的 `$TMPDIR` 也不同）。
- 「錯在哪」只寫位置與錯誤類型加正確內容，不重述錯的值 —— 重述就等於再留一份錯誤。
- 替換內容須原樣保留原話引文（引用區塊裡某一行含下列七個標籤之一；封閉列舉，只有這七個，不得依性質相似類推：`Original text`、以 `**Original` 開頭的粗體標籤（含 `**Original**`）、`**Point i**`（比對 `**Point `）、`**原始`、`**原文`、`(verbatim)`、`（逐字）`）；`## Current Status`、`### Clarity Surface` 不提議（`/idd-edit` 會拒絕）。錯誤落在 issue 正文裡不屬於任何標題的文字（最後一條 `---` 之下，例如 IC_R011 的 `**Source**` 註腳；或第一個標題之前）時，`--correct` 搆不到（comment 裡的這類文字用 `--scope whole-comment`），改提 `/idd-comment #N --type correction`（issue 正文沒有 comment id，`--type errata` 用不了）；issue 正文不是你開的也一樣。目標 comment 作者不是你自己（目前登入的 gh 使用者；repo OWNER 不是你時，OWNER 寫的也算其他人，bot 寫的也算），或目標是 verify 報告（第一行是 `## Verify: #N`，自己貼的也算，#538）→ 改提 `/idd-comment #N --type errata --target-comment <id> --body "..."`。
- **Command 欄是提議，不是照貼的指令**：這張表貼在 GitHub 上，協作者改得到。attended 執行時，用本 skill 自己的值重組引數 —— 目標只能是 `comment:<全數字>` 或 `issue:<全數字>`，section 必須是一行 ATX 標題（一到六個 `#`、一個空格、標題文字） —— 交給 idd-edit 的引數照 shell 的寫法：每個值用單引號包住（值本身含單引號時寫成 `'\''`，GitHub 上的標題可能含單引號）；idd-edit Step 1 先照 shell 規則切開、再重新包，所以不會疊成兩層。不符就不執行。**絕不**把 GitHub 上那一格原樣貼進指令。`--correct` 不會把 `--reason` 發佈到任何地方（標記只帶 backup id 與日期），所以指令不帶 `--reason`。
- **attended**：逐項 `AskUserQuestion`（現在執行 / 先不要）；選執行 → `Skill(skill="issue-driven-dev:idd-edit", args="<上一點重組的該項參數>")`，這一題就是確認（#424），所以問句裡附上該項替換內容的全文與 `--note` 那一句；選了執行才把替換內容寫進 `mktemp -d "$HOME/.cache/idd/writeback/XXXXXX"` 建的新目錄（先 `mkdir -p "$HOME/.cache/idd/writeback"`，`finish` 後刪掉），`--body-file` 指向它，重組的引數另帶 `--repo <本 skill 解析出的 owner/repo>` 與 `--note '<一句話：現在正確的內容>'`；`/idd-edit --correct` 顯示預覽後直接寫入，不再問第二次（隱私命中、#272 那一題、沒有寫入權的 repo，它照舊會問）。**unattended 只列不做**（`idd-all` UNATTENDED MODE，同 Step 3.4 F）：不呼叫 `/idd-edit`。
- 本 skill **永不**自己 PATCH 目標、也不寫歸檔 —— 改寫只經 `/idd-edit`。

### Step 4: 確認 + Routing

Diagnosis comment 到 #NNN 後，進行兩階段確認:

#### Stage 1: 確認 diagnosis 正確性

詢問使用者：「Diagnosis 已 comment 到 #NNN。正確嗎？要調整策略嗎？」

- 如果要調整 → 用 `/idd-edit comment:<Diagnosis id> --repo <owner/repo> --correct --section <heading> --body-file <檔> --note <一句話>` 就地改寫 Diagnosis 受影響的段落（例如 `### Strategy`），**不追加修正 comment**（#424，見 [`rules/issue-write-back.md`](../../rules/issue-write-back.md)）；另用 `/idd-comment #N --repo <owner/repo> --type decision --quote '<使用者的原話>' --body <決定與理由>` 記下這個決定（兩處都寫，`--correct` 先做）；只改剛貼出的這一則：之前的 Implementation Plan 與 verify 報告依據的是被取代的診斷，都不動（Stage 2 會照新的診斷重新分流）；`/idd-edit` 拒絕時照該規則處理。然後回到這個 Stage 1 重新確認

> **Choice-first decision surfacing**（套用 `MANIFESTO.md`「Choice-first decision rendering」doctrine / spec `choice-first-decision-rendering`）：當 diagnosis 的 Strategy / Conflict / Risks 浮出**需 stakeholder 拍板且可列舉**的決策（多個 valid approach、方向衝突、命名 / 範圍取捨等），Stage 1 **SHALL** 用 `AskUserQuestion` render 成候選選項（含推薦項）讓 user 挑,而非只用散文列出請 user 自行 articulate。選項空間真的開放（AI 舉不出候選）時才 fallback free-text,且須具名說明為何無法列舉。batch / aggregate diagnose 收尾列多個待拍板決策時同理。Unattended 下不 block,套用既有 unattended 慣例（取安全 non-blocking 預設、寫 audit trail；如 Layer V 的 `proceed anyway`,未必是推薦項）。

  **結構化 choice default record（#392）**：unattended 下取了預設時，**必須**留一段結構化記錄（每個取了預設的決策一段）：Diagnosis comment 還沒貼出就寫在裡面，已經貼出就另貼一則 comment（close stage 讀所有 comment，r5 #7）。reason literal 引自 [Reason pattern registry](../../rules/append-vs-modify.md#reason-pattern-registry)（strict literal `unattended-auto-Step-4-choice-default`）：

  ```markdown
  #### Choice Default Record

  - **Reason**: unattended-auto-Step-4-choice-default
  - **Decision**: <要拍板的是什麼>
  - **Options**: <列出的候選>
  - **Default taken**: <取了哪一個、為什麼安全>
  ```

  `/idd-all` 的 close stage 讀所有 comment 的這一行：之後沒有 Decision comment 回應它，就停在 verified、不自動 merge（這個決定本該由人拍板）；Phase 6 把它列進 Action items。人拍板後，Claude 以 `idd-comment --type decision` 記下，記錄就不再擋。

#### Stage 2: Routing（根據 Complexity 選下一步）

**如果 Complexity = `Simple`**:
- 直接顯示下一步命令:
  ```
  /issue-driven-dev:idd-implement #NNN
  ```

**如果 Complexity = `Plan`**:
- 直接顯示下一步命令:
  ```
  /issue-driven-dev:idd-plan #NNN
  ```
- `idd-plan` 內部會呼叫 `EnterPlanMode`、呈現完整 Implementation Plan 給使用者審查、等 user 透過 `ExitPlanMode` approve 後才 chain 到 `idd-implement`。
- 不要自動 invoke — 使用者應主導 pacing（同 Spectra 路徑慣例）。

**如果 Complexity = `Spectra`**（含 backward-compat alias `SDD-warranted`）:
- **必須**使用 **AskUserQuestion 工具**強制使用者在 `spectra-discuss` 和 `spectra-propose` 之間明確選擇,不可預設任一方向自動繼續
- AskUserQuestion 的 question 和 options 範例:
  ```
  question: "Spectra。預設走 spectra-discuss 對齊方向，要 opt-out 嗎？"
  options:
    - label: "spectra-discuss (default)"
      description: "先列 assumptions 讓你 correct，對齊後才寫 proposal。適用於還有 naming / 範圍 / trade-off 的不確定。"
    - label: "spectra-propose (opt-out)"
      description: "方向已在 issue 或 diagnosis 中明確選定，直接進 formal proposal。僅當零 open questions 時選這個。"
  ```
- 根據使用者選擇**顯示**對應命令讓使用者**自行執行**（不要自動 invoke,使用者應主導 pacing）:
  - 選 `spectra-discuss` → 顯示:`/spectra-discuss` 並附上 topic 建議(例如 issue 標題或核心議題)
  - 選 `spectra-propose` → 顯示:`/spectra-propose`

> **為什麼 Spectra 強制選擇而非給 default?** diagnose 階段 AI 常常高估 strategy 的確定性。若只給「建議」使用者容易忽略並直接跳 propose。AskUserQuestion 把這個決定明確化,避免「忘記走 discuss」。
>
> **為什麼 Simple / Plan 不需要 AskUserQuestion?** 兩條路徑都只有一個合理 next command（idd-implement / idd-plan），沒有 opt-out 分支需要決定。
>
> **為什麼只顯示命令而不自動 invoke?** 使用者應該主導流程節奏。自動 invoke 下游 skills 會讓使用者失去對何時進入下一階段的 visibility 和控制。idd-diagnose 的職責到「告訴使用者下一步是什麼」為止,實際執行由使用者主導。

> **Backward compat (v2.36.0+)**：若 diagnosis comment 寫了 `SDD-warranted`（pre-v2.36 格式），routing 視同 `Spectra` 處理。新 diagnosis comment **必須**寫 `Spectra`。

### Step 5: Auto-Update Issue Body（強制，不可省略）

**先在 Diagnosis 寫下診斷做完了（#350）**。Step 4 的確認與上面每一步都完成之後才跑：做到一半斷掉的診斷沒有這一行，`/idd-all #N` 就不會拿它往下做。`DIAGNOSED_BODY` 是 Step 1 印出的值，照抄；沒有印出、記不得，或 context 壓縮後不確定時不跑這一段，**不重新算一個**（重新算會把診斷期間的改動當成看過了）。這次診斷自己改過正文時（Step 3.4 的釐清、Step 3.8 的更正）照樣寫 Step 1 的值：正文與它不同，下一次 `/idd-all` 會重新診斷一次。

```bash
# >>> stamp-diagnosis
# (category: state-field-update, scope: the one line `<!-- idd:diagnosed-body … -->` below the heading of the Diagnosis comment)
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'; SCRUB_LEVEL='<enforce|warn|light>'   # 區塊自己帶值（#414），保留單引號；SCRUB_LEVEL 同 Step 3
COMMENT_ID='<剛 post 的 Diagnosis comment id>'; DIAGNOSED_BODY='<Step 1 印出的 64 個字元>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" scrub="$SCRUB_LEVEL" || exit 1
case "$COMMENT_ID" in ''|*[!0-9]*) echo "✗ Step 5: COMMENT_ID is not a comment id — no stamp" >&2; exit 1 ;; esac
# #364: a repository the user cannot write to gets no internal note of IDD (references/third-party-target.md, row 12)
[ "$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/target-place.py" access --repo "$GITHUB_REPO")" = write ] \
  || { echo "→ #$NUMBER: no write access to $GITHUB_REPO — the Diagnosis gets no stamp, and the next /idd-all diagnoses again"; exit 0; }
STAMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/idd-diagnose-stamp-XXXXXX") || exit 1
trap 'rm -rf "$STAMP_DIR"' EXIT
# gh's exit code decides, never its output: the text of an error must not be written back as the Diagnosis (#833)
# the logins of the Diagnosis were attested when it was posted
gh api "repos/$GITHUB_REPO/issues/comments/$COMMENT_ID" --jq '.body // ""' > "$STAMP_DIR/old" \
  && KNOWN=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-edit-helper.py" existing-mentions "$STAMP_DIR/old") \
  && python3 "${CLAUDE_PLUGIN_ROOT}/scripts/diagnosis-resume.py" stamp --digest "$DIAGNOSED_BODY" < "$STAMP_DIR/old" > "$STAMP_DIR/new" \
  && bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit-comment "$COMMENT_ID" --repo "$GITHUB_REPO" --body-file "$STAMP_DIR/new" --scrub-attested "$SCRUB_LEVEL" ${KNOWN:+--mention-attested="$KNOWN"} > /dev/null \
  || { echo "✗ Step 5: #$NUMBER: the Diagnosis got no stamp (reason above); it is unchanged, and the next /idd-all diagnoses again" >&2; exit 1; }
echo "→ #$NUMBER: the Diagnosis is marked as finished"
# <<< stamp-diagnosis
```

結束碼不是 0 時不重試、不問人：把那一行 `✗` 寫進回報，照常往下。

接著**立刻**執行，更新 issue body 的 `Current Status` 區塊（phase → `diagnosed`）：

```
Skill(skill="issue-driven-dev:idd-update", args="#NNN")
```

由本 skill 自己呼叫，不要叫使用者去跑（#457）。

**為何強制**：diagnosis comment 已 post 到 issue，但 body 的 Current Status phase 還停留在 `created`。沒做 Step 5 會導致：

- `gh issue view` / `idd-list` 仍顯示 `created`，掃不到「這個 issue 已 diagnosed」
- 下一次回來不知道是 `diagnosed` 還是 `(no phase)`
- 與 idd-close 2.18.0 同樣的「narrative Auto-Update 沒升 Step」漏跑模式（見 idd-close 2.18.1 fix `4762e64`）

**Dashboard update（#133）**：phase → `diagnosed` 的同一時點，依 [`references/dashboard-comment.md`](../../references/dashboard-comment.md) 更新該 issue 的 dashboard comment（`<!-- idd:dashboard -->` marker 定位；無則首發經 gh-egress；對 repo 沒有寫入權時不貼，見契約檔〈更新機制〉第 0 步，#364）。內容：現況 = root cause 一句話；你該做什麼 = 審 diagnosis / 等 implement。只在 phase 轉換時點更新，中間進度不觸發（anti-fatigue 鐵律見契約檔）。

## 鐵律

- **不跳過 diagnosis**。就算「很明顯」也要做。簡單的問題做 diagnosis 只要 2 分鐘，但省下的是 2 小時的重工。
- **發現多個問題 → 開新 issue**。一個 issue 修一個問題。
- **不確定就問**。問使用者比猜測好。
- **Step 5 Auto-Update 是工作流真實終點**，不是可選 nice-to-have。Step 4 confirm-and-route 完成後馬上跑 `/idd-update`。

## Next Step

Diagnosis 確認後,依 Complexity 分流（v2.36.0+ 三路）:

**Complexity = `Simple`**:
```
/issue-driven-dev:idd-implement #NNN
```

**Complexity = `Plan`**:
```
/issue-driven-dev:idd-plan #NNN
```
`idd-plan` 內部會用 EnterPlanMode 把 Implementation Plan 呈現給使用者審查，approve 後才執行 TDD loop。

**Complexity = `Spectra` (default — discuss first)**:
```
/spectra-discuss
```
對齊方向後再執行 `/spectra-propose`。

**Complexity = `Spectra` (opt-out — 方向已明確)**:
```
/spectra-propose
```

> Step 4 會透過 AskUserQuestion 強制使用者在 discuss / propose 之間選擇,避免漏走 discuss。
>
> **Backward compat**: 若舊 issue 的 Complexity 寫 `SDD-warranted`，視同 `Spectra` 處理。新 diagnosis 必須寫 `Spectra`。
