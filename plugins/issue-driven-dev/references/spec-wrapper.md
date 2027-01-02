# Spec wrapper：每一張實作的 issue 都留下規格（#480）

`idd-implement`（Simple tier）與 `idd-plan`（Plan tier）照這份契約，把 issue 的實作包進一個 Spectra change；Spectra tier 由 `idd-all` 照同一份契約收尾。規格依據是 capability `spec-on-every-issue`。機械判定都在 `scripts/spec-change.py`，這裡只寫誰在什麼時候呼叫它、看到什麼結果要做什麼。

其他 skill 不直接依賴 Spectra 的 skill 介面；要改 IDD 用 Spectra 的方式，只改這份契約與兩個 wrapper。

下面寫的 `openspec/` 指 Spectra 的規格目錄：`.spectra.yaml` 的 `spec_dir`，沒有這一欄就是 `openspec`（Spectra 3 新初始化的 repo 是 `docs/spectra`）。`spec-change.py` 照同一條規則解析。

## 1. Preflight（建立任何東西之前）

```bash
# #748: only the absolute entries of PATH: an empty or relative one is the repository, and a file in it would run
P_LEFT="$PATH:"; P_ABS=""; while [ -n "$P_LEFT" ]; do case "$P_LEFT" in /*) P_ABS="${P_ABS:+$P_ABS:}${P_LEFT%%:*}" ;; esac; P_LEFT="${P_LEFT#*:}"; done
# an empty PATH is the current directory too: with no absolute entry left, look nothing up (PR #853 review)
[ -n "$P_ABS" ] || { P_ABS=/nonexistent-idd-path; echo "✗ spec preflight: PATH holds no absolute directory, so no command is looked up; stopping" >&2; }; export PATH="$P_ABS"
PERM=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/lib/gh-rest.sh" repo-view --repo "$GITHUB_REPO" --json viewerPermission 2>/dev/null | jq -r '.viewerPermission // ""' 2>/dev/null)
case "$PERM" in
  WRITE|MAINTAIN|ADMIN) CAN_WRITE=yes ;;
  READ|TRIAGE|NONE) CAN_WRITE=no ;;
  *) CAN_WRITE="" ;;   # could not read it: stop, do not guess (see below)
esac
[ -n "$CAN_WRITE" ] || { echo "✗ spec preflight: cannot read this account's permission on $GITHUB_REPO ('$PERM'); stopping" >&2; PF='{"status": "error", "message": "the account permission on the repository could not be read"}'; PF_RC=2; }
[ -n "$CAN_WRITE" ] && { PF=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" preflight --cwd "$CWD" --can-write "$CAN_WRITE"); PF_RC=$?; }
# #742: one line holding one JSON object with a string status, and an exit code that belongs to that status;
# anything else stops before any routing status is printed
PF_STATUS=""
case "$PF" in *"
"*) ;; *) PF_STATUS=$(printf '%s\n' "$PF" | jq -sr 'if length == 1 and (.[0] | type) == "object" and (.[0].status | type) == "string" then .[0].status else "" end' 2>/dev/null) ;; esac
case "$PF_STATUS:$PF_RC" in
  ready:0|third-party:0|declined:0|linked-worktree:1|install-spectra:1|init-openspec:1|error:2)
    printf '%s\n' "$PF" | jq -r '"→ spec preflight: \(.status) \(.message)"' ;;
  *) echo "✗ spec preflight: status '${PF_STATUS:-unreadable}' and exit ${PF_RC:-none} do not go together, or the output is not one line of JSON; stopping" ;;
esac
if [ "$PF_STATUS:$PF_RC" = install-spectra:1 ] && [ "$(printf '%s\n' "$PF" | jq -r '.install // ""' 2>/dev/null)" = npm ]; then
  if ! . "${CLAUDE_PLUGIN_ROOT}/scripts/lib/unattended-state.sh" 2>/dev/null || ! type is_unattended >/dev/null 2>&1; then
    echo "✗ spectra install: cannot tell whether a person attends this run; not asking; stopping"
  else
    UA_MSG=$(is_unattended "$CWD" 2>&1); UA_RC=$?
    if [ "$UA_RC" = 0 ]; then echo "→ spectra install: not in an unattended run"
    elif [ -n "$UA_MSG" ]; then echo "✗ spectra install: the unattended marker was stale or unreadable; not asking; stopping"
    else echo "→ spectra install: ask"; fi
  fi
fi
```

| `status` | 做什麼 |
|---|---|
| `ready` | 往下走第 2 步 |
| `third-party` | 照沒有這份契約時的方式實作，不建立 `openspec/`；Implementation Complete 寫 `**Spec**: third-party clone` |
| `declined` | 這個 repo 的擁有者在 IDD 設定寫了 `"spec": "none"`（#626，見 [`config-protocol.md`](config-protocol.md)）：與 `third-party` 相同，不建立規格目錄；Implementation Complete 寫 `**Spec**: declined by the repository owner`。只有 preflight 回這個 status 時才能這樣宣告 |
| `linked-worktree` | 停下，不建立任何 artifact、不 commit。Spectra 在 linked worktree 裡會寫進主工作樹。改在主工作樹或獨立 clone 裡跑（`/idd-all` 在 Step 0.5 就停下，並印出建 clone 的指令，#880；主工作樹被別的 session 佔用時，`idd-implement` Step 0.4 會用 `scripts/idd-clone.py` 建一個，#488）。在 clone 裡，Spectra 的指令先 `cd` 到 clone 再下 |
| `install-spectra` | 先做第 2 步的判斷（#544）：不必寫規格就宣告 `no behaviour change` 往下，不裝任何東西。要寫規格才處理：印了 `→ spectra install: ask` 時照下面的「安裝 Spectra 的指令」做；其他情況停下，把 `message` 原樣轉給使用者（`update Spectra:` 開頭的，是找到的指令印不出它的 skill 內文，要更新，#648；先照「保持 Spectra 最新」更新，再跑一次 preflight，仍然這樣才停下，#747） |
| `init-openspec` | 先做第 2 步的判斷（#544）：不必寫規格就宣告 `no behaviour change` 往下，不建規格目錄。要寫規格就由這次 run 自己建，照下面的「建立規格目錄」，不停下來請人做（#503） |
| `error`、exit 64、沒有輸出、不是一行 JSON、上面沒列的 status、或印了 `✗ spec preflight:`、`✗ spectra install:` | 停下，回報 |

讀不到權限（`gh` 失敗、回空值或其他值）時停下，不猜：猜 `no` 會讓自己 repo 的 issue 不寫規格，猜 `yes` 會在別人的 repo 建 `openspec/`。

### 安裝 Spectra 的指令（#742）

Spectra 的指令是 `spectra`（桌面版）或 `spxa`（npm 套件 `@kaochenlong/spxa`）；preflight 兩個都認。`message` 寫出裝不起來的原因（桌面版已裝但指令不在 PATH、Windows、平台不支援、沒有 Node.js、Node.js 太舊、沒有 npm）；只有可以用 npm 安裝時，JSON 才帶 `"install": "npm"`，區塊才印 `→ spectra install:`。

- `→ spectra install: not in an unattended run`：不裝，停下，把 `message` 轉給人（裡面有安裝指令）。
- `→ spectra install: ask`：用 AskUserQuestion 問一次要不要用 npm 安裝 Spectra 的指令 `spxa`，說明安裝即表示接受 Spectra 的授權（`message` 裡有授權條款的網址），也說明 IDD 之後一天最多檢查一次有沒有新版並自動更新，無人值守的 run 也會，設 `IDD_SKIP_SPECTRA_UPDATE=1` 可以關掉（#747）。不同意就停下，把 `message` 轉給人。問不到人（例如 headless 的 `claude -p`、AskUserQuestion 不能用）或人沒有回答，都當作不同意，停下。同意就用一次 Bash 呼叫（timeout 600000）跑下面這一段。指令照抄這裡，不從 preflight 的輸出取：

  ```bash
  npm install -g @kaochenlong/spxa@latest || echo "✗ spectra install: npm failed (exit $?); stopping"
  ```

  印出 `✗ spectra install:` 就停下，把那一行與 npm 最後幾行輸出轉給人（Linux 的 musl 系統沒有對應的版本，會停在這裡）。npm 成功就重跑一次本步的 preflight 區塊，照上表處理；仍是 `install-spectra` 就停下，告訴人 npm 裝好了但 `spxa` 不在 PATH 上：把 `npm prefix -g` 印出的目錄底下的 `bin` 加進 PATH 再跑。不問第二次。
- 沒有寫入權的 clone（`third-party`）不裝任何東西。安裝不建連結、不寫狀態檔，也不跑裝好的指令。

### 保持 Spectra 最新（#747）

第 2 步決定要寫規格之後跑一次，在 propose 之前，也在下面的「建立規格目錄」之前（Bash 工具的 timeout 600000）：

```bash
cd "$CWD" && bash "${CLAUDE_PLUGIN_ROOT}/scripts/spectra-current.sh"
```

把它印的行轉給人，然後照原來的流程往下，不停下，也不問人。下面兩種情況先重跑一次本步的 preflight 區塊，照它的答案做：印了 `→ spectra update: failed:`，或沒有印出 `→ spectra update:` 就結束（例如時限到了）。正在用的那一份還能用時，答案和原來一樣，照樣往下。無人值守的 run 也跑：安裝那一題說過之後會自動更新；人自己裝的，README 寫了怎麼關掉。第一次安裝仍照上一段，無人值守時不裝。

- 一天最多檢查一次，記在 `~/.cache/idd/spectra-check/`（有設 `XDG_CACHE_HOME` 時在它底下）以日期為名的空資料夾。只更新正在用的那一份：npm 全域安裝的 `spxa`，或 Homebrew 裝的桌面版，而且版本的第一個數字相同（`spxa` 裡的 Spectra 也一樣）；其他情況只說一聲，`spxa` 新版的授權條款不同時也是，由人自己讀過再更新。npm 的新版先裝在原來那一份旁邊，印得出 skill 內文才換上；桌面版先留一份複本，新版不能用就放回去。人可以設 `IDD_SKIP_SPECTRA_UPDATE=1` 整個關掉。
- 不必寫規格、preflight 回 `third-party` 或 `declined`、或照上表要停下的 status，都不跑。
- 例外是 `install-spectra` 而 `message` 以 `update Spectra:` 開頭：要寫規格就先跑這一段，再重跑一次本步的 preflight 區塊，照它的答案做；仍然是這個答案就停下。只做一次。`/idd-all` 在 Phase 0 問到這個答案時（`scripts/spec-preflight-early.sh`）印一行就往下走，留到這裡更新；它不查那一份能不能更新，所以更新不了的也會往下走，到這裡才停。更新關掉時就停在那裡。
- `→ spectra desktop app:` 那一行是說桌面版裝了、用的卻是 npm 的指令，並寫出改用桌面版的做法。由人決定，不替人改連結。

### 建立規格目錄（#503）

要寫規格、而 preflight 回 `init-openspec` 時，在這張 issue 的 branch 上跑（direct-commit 就在目前的 branch；`idd-plan` 這時還沒有 branch，不跑，留給 `idd-implement`）：

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" init --cwd "$CWD" --issue "${NUMBER:-${N:-}}"
```

它在最上層跑 `spectra init --tools claude`，把產生的檔案放進一個獨立的 commit，跟著這張 issue 的 PR 一起審、一起合併，不另外推預設 branch。`CLAUDE.md` 與 `.gitignore` 的既有內容保留，Spectra 只加自己的段落；`.claude/settings.json` 還原成原樣（Spectra 會改 `includeGitInstructions`，規格用不到）；已經有 `.claude/skills/spectra-*` 時不帶 `--tools`，免得蓋掉。

- 上一次建好檔案、commit 卻失敗（例如 hook 拒絕）時，preflight 會再回 `init-openspec`；重跑同一個指令只補那個 commit，不重跑 Spectra。
- 印 `ok`：告訴使用者這個 repo 現在有規格目錄、`committed` 列了哪些檔案；`left` 有檔案時，說明那些檔案原本就有沒 commit 的修改，所以沒放進 commit。然後重跑一次本步的 preflight 區塊，回 `ready` 才往下。
- 印 `error`、結束碼 64 或沒有輸出：停下，把 `reason` 轉給人。
- 擁有者不要規格目錄時，在 IDD 設定寫 `"spec": "none"`（#626），之後不會再建。

### 呼叫 Spectra 的 skill（#613、#648、#513）

第 3 到 5 步、`idd-implement` 與 `idd-all` Phase 3b 寫的 `Skill(skill="spectra-<名稱>", …)` 有兩種跑法，呼叫之前在一次沒有先 `cd` 的 Bash 呼叫裡跑這一段決定：

```bash
HERE_TOP=$(git rev-parse --show-toplevel 2>/dev/null); RUN_TOP=$([ -n "${CWD:-}" ] && git -C "$CWD" rev-parse --show-toplevel 2>/dev/null)
if [ -n "$RUN_TOP" ] && [ "$HERE_TOP" = "$RUN_TOP" ]; then echo "→ spectra skills: Skill tool, when the session lists them"
else echo "→ spectra skills: instructions"; fi
```

- 印 `Skill tool`，而且 session 的 skill 清單裡有那個 skill → 用 Skill 工具呼叫。
- 其他情況（印 `instructions`；清單裡沒有，例如 repo 只跑過 `spectra init`，或 skill 檔是這次 run 才建的）→ 讀 Spectra 指令自己印的同一份內文，當成那個 skill 照做，引數照寫的用。不停下，也不改用別的做法。名稱不帶 `spectra-` 前綴（帶了會回 `Unknown skill`）：

  ```bash
  SPECTRA=$(bash -c 'type -P spectra || type -P spxa')   # #742: the executable, as the preflight finds it (spxa: the npm package)
  cd "$CWD" && "$SPECTRA" instructions --skill propose   # propose | apply | verify | discuss
  ```

  照做時每一個 `spectra` 指令都先 `cd "$CWD" &&` 再下，讀寫的檔案也都在 `$CWD` 底下：Spectra 沒有目錄選項，而 Skill 工具在 session 的目錄執行（`spectra-verify` 還會分出去跑），看不到另一個 clone 裡的 change。

`spectra-discuss`（只有 `idd-all` Phase 3b 用）例外：session 沒有它、`instructions --skill discuss` 又印不出內文時，略過 discuss，不停下：拿 Diagnosis 的 Strategy 當結論直接 propose，並在 Implementation Complete 寫明。preflight 只確認 `propose`、`apply`、`verify`，少了這三個才寫不成規格。

走過 `instructions` 的話，在 Implementation Complete 寫一行是哪幾個（例如「propose、apply、verify 照 `spectra instructions --skill` 的內文做，因為 run 在另一個 clone」）。

下文寫 `spectra` 的子指令（`spectra archive`、`spectra unpark` 等），PATH 上沒有 `spectra`、只有 `spxa` 時一律換成 `spxa`；bash 區塊在第一次呼叫之前用 `bash -c 'type -P …'` 選執行檔（zsh 的 `type` 沒有 `-P`）（不經 alias 或函式，與 preflight 找到的相同）。
Spectra 的 skill（`spectra-discuss`、`spectra-propose`、`spectra-apply`、`spectra-verify`）內文寫的是 `spectra`，所以只有 `spxa` 時，呼叫它們的 args 末尾附上這一行：

> Spectra's command on this machine is spxa: run every `spectra <subcommand>` in your instructions as `spxa <subcommand>`.

## 2. 決定這張 issue 留下什麼

Preflight 回 `init-openspec` 或 `install-spectra` 時也先做這一步（#544）。

<!-- >>> no-behaviour-change：scripts/lib/reviewrules.py 把這兩行標記之間的文字逐字交給 reviewer，定義與四種豁免只寫在這裡（#876） -->
先問一句：這張 issue 的改動，會不會讓 repo 裡任何 skill、script、hook、rule 的行為不同（印出或貼出的文字、結束碼、寫入或刪除的檔案、對外的呼叫、問的問題、跑的步驟）？

- 會 → 寫規格（第 3 步起）。
- 不會 → 宣告 `**Spec**: no behaviour change`，跳到第 6 步。只有這四種，不得依性質相似類推第五種：
  - (a) 只改沒有東西會執行的文件或敘述。skill、rule、會被 skill 執行的 reference 不算文件。
  - (b) 一次性的分析：沒有呼叫者的 script 與它的報告。
  - (c) 只改測試或 CI 設定。
  - (d) 重構之後，上面列的每一種行為都沒有變。
<!-- <<< no-behaviour-change -->

- 做完但 repo 內沒有任何改動的 issue（工作在 repo 以外，例如清理這台機器的 worktree）用 (d)：沒有改動，每一種行為自然都沒有變。Implementation Complete 另外寫一行 `**Repository change**: none`（#866）；`idd-close` 靠它分辨「做完、沒有改動」與「放棄」，判定在 `scripts/no-repo-change.py`。

宣告會被 `idd-verify` 的 Regression lens 審：範圍內有任何行為改動就是 HIGH。拿不準就寫規格。

## 3. Propose

change 名稱是 `idd-<N>-<slug>`（slug 取 issue 標題，小寫英數與連字號）。標題沒有英文字母或數字時 slug 是空的，名稱寫 `idd-<N>-change`：`idd-<N>-` 不是合法的 change 名稱，`idd-<N>` 則不會被 `open-change` 找到（#935）。這張 issue 丟掉過的 change（repo 共用的 git 目錄，`git rev-parse --git-common-dir`，的 `idd-discarded-changes/` 底下，`idd-plan` 留的，#497）名稱不再用，在後面加 `-2`、`-3`：同名的 `## Spec tasks` 留言已經在 issue 上時，新的 tasks 不會貼出來。在 propose 或貼任何留言之前，先看這張 issue 有沒有開著的 change（上一次 propose 之後中斷時會有），有的話讀最新的 Implementation Plan 怎麼說。「有沒有開著的 change」只有一個實作，`spec-change.py open-change`（#500）：它在 `--cwd` 裡呼叫 Spectra（Spectra 沒有目錄選項，在別的目錄呼叫會讀到別的 repo 的 change），issue 號不是十進位數字、清單讀不到、不是 JSON 或形狀不對時回 `error`，不讀成沒有 change。`idd-plan` Step 2 用同一個指令。

```bash
SPEC_STEP3=""; EXISTING=""
OPEN=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" open-change --cwd "${CWD:-.}" --issue "${NUMBER:-0}")
case "$(printf '%s' "$OPEN" | jq -r '.status // "error"' 2>/dev/null)" in
  open) EXISTING=$(printf '%s' "$OPEN" | jq -r '.change') ;;
  none) SPEC_STEP3="propose" ;;
  *) SPEC_STEP3="stop: the change list could not be read ($(printf '%s' "$OPEN" | jq -r '.reason // "no answer"' 2>/dev/null)); fix that and run again" ;;
esac
if [ -z "$SPEC_STEP3" ]; then
  C_JSON=$(mktemp)
  if gh api "repos/$GITHUB_REPO/issues/$NUMBER/comments" --paginate > "$C_JSON" 2>/dev/null; then
    PLAN=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" plan --comments "$C_JSON" --authors writers-or-operator)
  else
    PLAN='{"form": "unreadable", "change": ""}'
  fi
  rm -f "$C_JSON"
  FORM=$(printf '%s' "$PLAN" | jq -r '.form // "unreadable"' 2>/dev/null); NAMED=$(printf '%s' "$PLAN" | jq -r '.change // ""' 2>/dev/null)
  case "$FORM" in
    change) [ "$NAMED" = "$EXISTING" ] && SPEC_STEP3="go on with $EXISTING" \
              || SPEC_STEP3="stop: the newest plan names $NAMED, not the open change $EXISTING; run /idd-plan to present the Implementation Plan for approval" ;;
    proposed) SPEC_STEP3="stop: the newest plan is proposed (change ${NAMED:-unnamed}) and not approved for the open change $EXISTING; run /idd-plan, which presents the Implementation Plan for approval" ;;
    *) SPEC_STEP3="stop: no approved plan names the open change $EXISTING (plan: ${FORM:-unreadable}); run /idd-plan to present the Implementation Plan for approval" ;;
  esac
fi
printf '→ spec step 3: %s\n' "$SPEC_STEP3"
```

Implementation Plan 留言（Plan tier 由 `idd-plan` 貼，Simple 由 `idd-implement` Step 2 貼）有剛好一行 `**Spec plan**:`，五種寫法：`**Spec plan**: proposed (change <名稱>)`（`idd-plan` 進 plan mode 前寫，核准後改成 `change <名稱>`）、`**Spec plan**: change <名稱>`、`**Spec plan**: no behaviour change (<a|b|c|d>)`、`**Spec plan**: third-party clone`、`**Spec plan**: declined by the repository owner`。`idd-implement` 與修正輪在 propose 之前貼 plan 行；經 `idd-plan` 的 run，plan 行由 `idd-plan` 在核准時寫成 `change <名稱>`，核准之後才由 `idd-implement` propose。所以中途斷掉的 run 重跑時，找得到點名它那個 change 的 plan。核准過的那一則（標題是 `## Implementation Plan (Plan tier)`）`idd-implement` 不改：propose 之後，change 的 tasks 另貼成一則 `## Spec tasks (change <名稱>)` 留言，不帶 checkbox，有寫入權的帳號或執行這次流程的帳號已經貼過就不再貼；`idd-implement` 自己貼的 plan 才把清單改成 tasks（#499）。`spec-change.py plan --authors writers-or-operator` 讀的是最新一則由有寫入權的帳號，或執行這次流程的帳號（`gh api user`；它對這個 repo 沒有寫入權時也算，#840）貼、以 `## Implementation Plan` 開頭的留言；`idd-implement` 看標題時看的也是這一則，其他帳號貼的 plan 與 Spec tasks 留言都不算。誰的留言算數只有這兩種，定義在 `scripts/lib/commentauthor.py`；`idd-close` 的規格閘門讀 Implementation Complete 時只認有寫入權的帳號（結案本來就要寫入權）。

| `→ spec step 3:` 印出的 | 做什麼 |
|---|---|
| `propose` | 往下 propose（下一段） |
| `go on with <名稱>` | 不再 propose；先跑下面那段 `scrub-authors`（拿掉作者 email），再到第 4 步 |
| `stop: …` | 停下，把那一行轉給人，不 apply。清單讀不到時先修好再跑；其餘的 `stop:` 都是開著的 change 沒有核准過的 plan 點名它（`proposed`、沒有 plan 點名它、最新的 plan 點名別的 change），要重跑 `/idd-plan`：它先問要丟掉這個 change，還是先貼出它的內容（#497），再呈現 Implementation Plan 給人核准；貼出來看過、核准後，plan 行才寫上這個 change |

沒有 → 呼叫 `Skill(skill="spectra-propose", args="<change 名稱>：<需求，取自 Diagnosis 的 Strategy>。輕量形式：不做 discuss、不寫 design。")`，並在 args 寫明：

- 輕量形式（Simple 與 Plan tier 都用；經 `idd-plan` 的 run 在核准之後才 propose）：不做 discuss、不寫 design，只寫短的 proposal、spec delta 與 tasks。
- 每一條新增或改到的 requirement 二選一。寫得出檢查的：至少一個 `##### Example:`，標題在該 capability 裡唯一，每個 Example 都有一個帶標記的測試。整條都寫不出檢查的：**不寫** `##### Example:`，在 requirement 底下寫一行 `No executable check:` 加理由。
- 兩者不能併用來省掉測試：第 5 步的 `links` 只在 requirement 底下**沒有任何** `##### Example:` 時才讀 `No executable check:` 那一行；只要有 Example，每個 Example 都要找得到標記，那一行不算數，檢查回 `missing`。第 4 步的 `delta-check` 會先列出寫在 Example 底下的那一行與重複的 Example 標題（#657）；留到封存之後才改，要另開一輪 `idd-<N>-fix<k>`。
- 所有 Example 共用的定義（例如 fixture）新的 capability 放在 `## Purpose` 底下的 `###` 子段落；主規格已經有這個 capability 時寫進用到它的 requirement，因為封存保留原本的 Purpose，不採用 delta 的。`spectra archive` 只留 Purpose 與 Requirements，delta 裡其他的 `##` 段落會消失，沒有任何訊息（#557）。
- tasks 裡每個 Example 對應一個測試 task，測試檔要帶標記 `spectra-scenario: <capability> / <Scenario 標題> / <Example title>`（Scenario 是 Example 所在的那一個）：第 5 步的連結檢查與 `spectra coverage` 都讀它（#795）。只寫 `spec-example: <capability> / <Example title>` 的舊測試在連結檢查照樣算數、不必改，但 `spectra coverage` 讀不到；`spectra-verify` 對這種測試回報沒有覆蓋時，以連結檢查為準。
- `spectra coverage`（`spectra-verify` 會跑它）把 Scenario 本身另算一筆，所以每個 Example 都有標記時 `missing` 仍然不是 0（#899）。用 `spectra coverage <change 名稱> --json` 分辨：`example` 是 `null` 的那一筆是 Scenario 本身，屬於預期，不必為它補標記；`example` 有名字的那一筆，是那個 Example 沒有 `spectra-scenario:` 標記，也沒有舊標記時就是真的漏了測試。該不該補一律以第 5 步的連結檢查為準。
- 「跑過既有測試、沒有改」是事實，不是工作：不寫成 task，也不寫成打勾項目，寫在 Implementation Complete 的 `**Tests**:` 那一行（#874）。`/idd-close` 把提到測試的打勾項目當成宣稱改了測試，只改文件或規格的 issue 會因此停在沒有結案。要寫會失敗的測試、改測試的 task 照寫。
- 合併之後才做得到的工作不寫進 `tasks.md`（#665）：封存在開 PR 之前，這種 task 勾不完，刪掉又會被 `spectra-verify` 判成沒做。包括合併本身、合併後的安裝或部署、要等別人確認才能做的關閉。proposal 也不承諾它們；寫在 Implementation Complete 的 `### After the merge`（第 6 步）。
- 要替 requirement 改名時，照 Spectra 3.0.0 會套用的寫法（#617）：delta 的 `## RENAMED Requirements` 底下，名稱**不包反引號**，`TO:` 縮排兩格、接在 `FROM:` 那一項底下：

  ```markdown
  - FROM: ### Requirement: 舊名
    TO: ### Requirement: 新名
  ```

  名稱包了反引號時 `spectra validate` 照樣通過、沒有警告，`spectra archive` 卻回報 `renamed: 0`：主規格的標題沒變，也沒有錯誤訊息。同一個 delta 又用 `## MODIFIED Requirements` 改這一條時，MODIFIED 底下寫**舊名**（Spectra 3.0.0）；3.1.0 反過來，要寫**新名**，寫舊名時封存會拒絕。兩版都會在 `spectra validate` 印出宣告的操作比套用的多，第 4 步的 `delta-check` 會把它列出來，照它改成另一個名稱。

標記也可以在 submodule 的已追蹤檔案裡，讀的是主 repo 記錄的 commit；搜尋 submodule 需要 git 2.45 或更新版本。檢查時 submodule 要已經取出，否則找不到標記的 Example 會讓檢查回 `error`。
標記在 submodule 時，檢查前先跑 `git submodule update --init --recursive`；這會連到該分支的 `.gitmodules`、以及它為各 submodule 記錄的 commit 裡的 `.gitmodules` 所指定的位址，並把抓到的內容取出到工作樹；只在信任該分支與它記錄的 commit 時執行。部分 clone 的 submodule 必須先備齊記錄的 commit 所需的物件，因為檢查不會抓取物件。樹裡記成 submodule、`.gitmodules` 卻沒有對應項目的路徑無法取出，必須補上對應項目，或從樹裡移除該路徑。

無人值守的 run（照 [`unattended-contract.md`](unattended-contract.md) 判定）不能停在 Spectra 的問題上。先判定一次：

```bash
. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/unattended-state.sh"
is_unattended "$CWD" && echo "→ spec wrapper: unattended" || echo "→ spec wrapper: attended"
```

印 `unattended` 時，`spectra-propose` 與第 4 步 `spectra-apply` 的 args 末尾都附上這一段（attended 時不附，Spectra 的問題照常問人）：

> UNATTENDED MODE — called by an IDD spec wrapper (references/spec-wrapper.md).
> - Skip every AskUserQuestion checkpoint. Where you would ask, make the most conservative choice and write it into the artifact as a line starting with `ASSUMPTION:`.
> - Do not ask whether to park or apply. Do not ask whether to continue a parked change.
> - Every commit references the issue as `(#<N>)` at the end of the subject.

`spectra-propose` 結束時會 park 這個 change：parked 的 change 不在工作樹，`tasks.md` 要 unpark 之後才讀得到（#658）。propose 之後要讀 tasks 的 wrapper（`idd-implement` Step 2 改寫 plan 清單或貼 `## Spec tasks`）用 `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" tasks --cwd "$CWD" --change <名稱>`：它先 unpark 再讀，印 `"status": "ok"` 與 `tasks`；印 `"status": "stop"`（清單讀不到、unpark 失敗、沒有 `tasks.md`、或一個 task 都沒有）時 wrapper 停下回報，不改也不貼留言。它 unpark 過（`"unparked": true`）就再跑一次下面的 `scrub-authors`。第 4 步的 unpark 照舊，已經 unpark 的不會再做一次，也不交給 `spectra-apply` 去問。

propose 之後、或印 `go on with` 沿用開著的 change 時，在任何 commit 之前拿掉 Spectra 寫進 change metadata 的作者 email（#611）：跑 `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" scrub-authors --cwd "$CWD"`。它只改規格目錄 `changes/` 底下未追蹤或與 HEAD 不同的 `.openspec.yaml`，把 `created_by`、`archived_by` 行尾 `<…@…>` 的部分拿掉、名字留著，其他位元組不動；已經 stage 的檔改完會再 stage 一次，暫存區不留舊的地址；先讀完、檢查完所有檔才寫，讀檔或檢查時出錯就一個檔都不改，寫檔或重新 stage 時出錯則在訊息裡列出已經改過的檔。印 `ok` 時，`cleaned` 有檔案就印 `→ spec metadata: removed the author's address from <檔案>`，沒有就印 `→ spec metadata: no address found`；印其他結果就停下回報，不 commit。每個 repo 都跑，不看它公開或私有。

## 4. Apply

```bash
CHANGE="<change 名稱>"
SPECTRA=$(bash -c 'type -P spectra || type -P spxa')   # #742: the executable, as the preflight finds it (spxa: the npm package)
if "$SPECTRA" list --parked --json | jq -e --arg n "$CHANGE" 'any(.parked[]?; .name == $n)' >/dev/null; then
  "$SPECTRA" unpark "$CHANGE" && echo "→ unparked $CHANGE"
fi
```

unpark 之後、apply 之前再跑一次 `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" scrub-authors --cwd "$CWD"`，印法與第 3 步相同，不是 `ok` 就停下（#611）。`spectra park` 會把 change 移出工作樹，第 3 步那一次看不到它；unpark 把它連同作者 email 一起移回 `changes/`。

接著檢查 delta 裡有沒有封存時會安靜消失或不套用的東西（#557、#617），這時改最便宜：

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" delta-check --cwd "$CWD" --change "$CHANGE"
```

印 `ok` 就往下。印 `fix` 時照每一項的 `what` 改那個 `file`（例如把會被丟掉的 `##` 段落搬到它說的地方，改名改成會套用的寫法），再跑一次；這是自己寫的 delta，直接改，不停下問人。最多改兩次，還不是 `ok` 就停下回報。印 `error` 或沒有輸出就停下回報。

然後 `Skill(skill="spectra-apply", args="<change 名稱>")`（無人值守時附上第 3 步那一段）。每個 Example 的測試先寫、先看到它失敗，再寫程式。進度記在 change 的 `tasks.md`，不另外建 TaskList。

## 5. Close-out（verify 之前，順序固定）

1. `Skill(skill="spectra-verify", args="<change 名稱>")`，跑法照第 1 步的「呼叫 Spectra 的 skill」。回報找不到這個 change 不算跑過：改用 `instructions` 再做一次（#513）。回報 critical 就修；修不了就停下回報，不封存。它列的覆蓋率 `missing` 照第 3 步說的分辨（#899）。
2. `spectra archive <change 名稱> -y`。先再跑一次第 4 步的 `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" delta-check`（apply 期間 delta 可能改過），`ok` 才封存，用這一段跑（只有 `spxa` 時用 `spxa`）：

   ```bash
   CHANGE="<change 名稱>"
   SPECTRA=$(bash -c 'type -P spectra || type -P spxa')   # #742: the executable, as the preflight finds it (spxa: the npm package)
   "$SPECTRA" archive "$CHANGE" -y
   ```

   以 1 結束並印 `Archive recovery snapshot already exists: …` 時（#902）：先前封存過這個 change，那個 commit 還沒推就用 `git reset` 退回了，而封存留下的快照被 git 忽略，沒有跟著退回。快照可以移開，但要先確認那次封存真的整個退回了；下面這一段確認之後才移，而且只移到旁邊，不刪除：

   ```bash
   CHANGE="<change 名稱>"
   SPEC_DIR="openspec"   # .spectra.yaml 的 spec_dir；沒有這一欄就是 openspec
   TOP=$(git -C "$CWD" rev-parse --show-toplevel 2>/dev/null); REDO_STOP=""; DAY='[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
   if [ -z "$TOP" ] || [ ! -d "$TOP/$SPEC_DIR/changes/$CHANGE" ]; then REDO_STOP="$SPEC_DIR/changes/$CHANGE is not in the working tree"
   elif [ -n "$(find "$TOP/$SPEC_DIR/changes" -maxdepth 2 -path "*/archive/$DAY-$CHANGE")" ]; then REDO_STOP="$CHANGE is still under $SPEC_DIR/changes/archive"
   elif ! DIRTY=$(git -C "$TOP" --literal-pathspecs status --porcelain --untracked-files=all -- "$SPEC_DIR/specs") || [ -n "$DIRTY" ]; then REDO_STOP="$SPEC_DIR/specs differs from HEAD, so the earlier archive is not undone"
   fi
   SNAPS=$([ -n "$REDO_STOP" ] || find "$TOP/.spectra/snapshots" -mindepth 1 -maxdepth 1 -type d -name "$DAY-$CHANGE" 2>/dev/null)
   [ -n "$REDO_STOP$SNAPS" ] || REDO_STOP="no snapshot of $CHANGE under .spectra/snapshots"
   if [ -z "$REDO_STOP" ]; then
     ASIDE="$TOP/.spectra/snapshots-set-aside/$(date +%Y%m%dT%H%M%S)-$$"
     # ( … ): zsh runs the last part of a pipeline in this shell, where the exit would end the block without a word
     mkdir -p "$ASIDE" && printf '%s\n' "$SNAPS" | ( while IFS= read -r SNAP; do mv "$SNAP" "$ASIDE/" || exit 1; done ) || REDO_STOP="the snapshot could not be moved"
   fi
   if [ -n "$REDO_STOP" ]; then echo "✗ spec re-archive: $REDO_STOP; stopping"; else echo "→ spec re-archive: moved the snapshot to $ASIDE; archive again"; fi
   ```

   印 `→ spec re-archive:` 就把上面的 `delta-check` 與封存再跑一次；仍然停下，或印 `✗ spec re-archive:`，就停下回報。封存的 commit 已經推送時不退回：照第 7 步另建一個 change。

3. 確認封存落在要 commit 的這個工作樹：`openspec/changes/<change 名稱>/` 不見了，`openspec/changes/archive/` 底下多了 `<日期>-<change 名稱>`。沒有就停下。然後核對主規格、收拾封存留下的東西：

   ```bash
   python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" archive-settle --cwd "$CWD" --change "$CHANGE" --issue "${NUMBER:-${N:-}}"
   ```

   - `ok`：主規格有 change 說的每一個段落、新增、修改、改名與移除，連內文也一致。它順手做了兩件事，印在 `removed` 與 `untraced`：這個 change 移除了某個 capability 的最後一條 requirement 時，刪掉那份只剩 Purpose 的主規格（#664）；追溯區塊（`<!-- @trace … -->`）的 `code:`、`tests:` 只留這張 issue 的 commit 改過的檔案（Spectra 會把工作區裡不相干、沒追蹤的檔名也寫進去，#678）。兩者都跟封存放進同一個 commit。`spectra archive` 從 `.gitignore` 拿掉自己那一行、或拿掉主規格檔尾的換行時，它也放回去（`.gitignore` 印在 `restored`，#789）。
   - `mismatch`：封存漏掉了 `mismatch` 列的東西。不 commit，停下，把那幾行轉給人；工作樹裡的封存與主規格保持原樣。
   - `error`、結束碼 64 或沒有輸出：停下回報，不 commit。

   確認之後跑 `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" scrub-authors --cwd "$CWD"`，拿掉 `spectra archive` 寫進 `archived_by` 的 email（#611），印法與第 3 步相同；不是 `ok` 就停下，不 commit。
4. commit：`chore: archive <change 名稱> (#N)`，只放 `archive-settle` 印的 `commit` 那幾個路徑：對每一個跑 `git -C "$CWD" --literal-pathspecs add -A -- <路徑>`，再 `git -C "$CWD" --literal-pathspecs commit -m … -- <同樣那幾個路徑>`，不用 `git add -A`。`--literal-pathspecs` 讓 `*`、`?` 這類字元照字面讀，不會比對到 `outside` 的檔；`commit -- <路徑>` 只收這些路徑，別人先暫存的檔不會進來。`outside` 有東西時印出來：那是工作樹裡別的改動，或封存動到的其他檔，不放進這個 commit，也不還原；不停下。
5. 連結檢查：

```bash
# #547: a repository without a remote, opted into its local branch by spec_archive, starts at the issue's
# baseline (link-base prints ok); with no entry link-base prints remote and the default branch is fetched as before.
# The issue number: NUMBER in the skills that call this contract, N in idd-all. A remote repository never reads it.
ISSUE_N="${NUMBER:-${N:-}}"
LB=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" link-base --cwd "$CWD" --issue "${ISSUE_N:-none}" 2>/dev/null)
LB_STATUS=$(printf '%s' "$LB" | python3 -I -c 'import json,sys; print(json.loads(sys.stdin.read() or "{}").get("status", ""))' 2>/dev/null)
SPEC_BASE=""
if [ "$LB_STATUS" = ok ]; then
  SPEC_BASE=$(printf '%s' "$LB" | python3 -I -c 'import json,sys; print(json.loads(sys.stdin.read()).get("base", ""))')
  printf '%s' "$LB" | python3 -I -c 'import json,sys; d=json.loads(sys.stdin.read()); print("→ link check from %s (%s; spec_archive local mode)" % (d["base"][:7], d["from"]))'
elif [ "$LB_STATUS" = remote ]; then
  # Only a repository that has a remote is fetched: without one, git would read a local path named origin.
  LB_HAS_REMOTE=$(printf '%s' "$LB" | python3 -I -c 'import json,sys; print(json.loads(sys.stdin.read() or "{}").get("has_remote") is True)' 2>/dev/null)
  if [ "$LB_HAS_REMOTE" = True ]; then
    DEFAULT_BRANCH=$(gh api "repos/$GITHUB_REPO" --jq .default_branch 2>/dev/null) || DEFAULT_BRANCH=""
    if [ -n "$DEFAULT_BRANCH" ] && git -C "$CWD" fetch -q origin -- "$DEFAULT_BRANCH" 2>/dev/null; then
      SPEC_BASE=$(git -C "$CWD" merge-base HEAD FETCH_HEAD 2>/dev/null)
    fi
  else
    echo "✗ spec close-out: link-base: this repository has no remote, so the default branch is not fetched; $(printf '%s' "$LB" | python3 -I -c 'import json,sys
try: print(json.loads(sys.stdin.read()).get("reason", ""))
except Exception: print("")' 2>/dev/null); stopping" >&2
  fi
else
  echo "✗ spec close-out: link-base: $(printf '%s' "$LB" | python3 -I -c 'import json,sys
try: print(json.loads(sys.stdin.read()).get("reason", "") or "link-base printed nothing readable")
except Exception: print("link-base printed nothing readable")' 2>/dev/null); stopping" >&2
fi
if [ -n "$SPEC_BASE" ]; then
  python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" links --base "$SPEC_BASE" --cwd "$CWD"
elif [ "$LB_STATUS" = remote ] && [ "${LB_HAS_REMOTE:-}" = True ]; then
  echo "✗ spec close-out: cannot find where this branch left the default branch (reading the default branch from GitHub, git fetch or git merge-base failed)$(printf '%s' "$LB" | python3 -I -c 'import json,sys
try: r = json.loads(sys.stdin.read()).get("reason", "")
except Exception: r = ""
print("; link-base: " + r if r else "")' 2>/dev/null); stopping" >&2
fi
```

`git merge-base HEAD FETCH_HEAD`（剛從遠端 fetch 的預設 branch）在 PR path 是分岔點；在 direct-commit path 是 run 還沒推的 commit 之前那一個。程式 repo 沒有 remote、用 `spec_archive` 指到本機 branch 時（#547，見 `config-protocol.md`），沒有「還沒推的 commit」這條界線，起點改由 `link-base` 給：這張 issue 的 baseline tag（`auto_tag.baseline_format`，預設 `idd-<N>-baseline`；是 HEAD 的祖先、而且不是 HEAD 本身時），否則 HEAD 歷史裡第一個引用這張 issue 的 commit 的父 commit（那個 commit 是 root commit 時用 git 的空 tree，#563）——引用指 `#<N>`（左右邊界同 `pr-issue-matching.md`），或設定檔 `github_repo` 那個 repo 的 `<owner>/<repo>#<N>`（程式 repo 與 issue repo 分開時 commit 就是這樣寫的）；兩者都沒有就停下，不退回 `merge-base`（direct-commit 時那是 HEAD，範圍是空的）。沒有設定的 repo，`link-base` 回 `remote`、不讀 issue 號，照舊 fetch；但回答裡的 `has_remote` 不是 true（repo 根本沒有 remote）時不 fetch，停下並說明（git 會把名為 `origin` 的本機路徑當成 remote）。錯誤訊息以 `link-base:` 開頭。沒有印出 JSON（`SPEC_BASE` 取不到）就停下回報。`missing` 就補測試或標記再跑一次。要改的是 requirement 本身（例如寫了一個寫不出檢查的 Example）時，不改 `archive/` 底下的檔案，也不繞過 Spectra 直接改主規格：照第 7 步另建一個 change 修改那條 requirement，封存後再跑。`error` 停下回報。

6. 確認宣告與 HEAD 一致：把第 6 步要貼的 `**Spec**:` 行寫進一個暫存檔，跑 `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/spec-change.py" archived --file <暫存檔> --cwd "$CWD" --ref HEAD`，要 `pass`。

## 6. Implementation Complete 的宣告

留言第一行是標記，之後有剛好一行 `**Spec**:`：

```markdown
<!-- idd:comment type=implementation-complete -->
## Implementation Complete

**Spec**: change idd-42-fix-timeout

### Checklist (synced from tasks.md)
- [x] 1.1 the test of the Example
- [~] Strategy 的第 3 項 — skipped: 原因
```

`### Checklist` 一定要有，而且在 `idd-verify` 之前就要貼出（#551）：`/idd-close` Step 0 靠它判斷 Diagnosis〈Strategy〉與 Implementation Plan 的 checkbox 已經被取代，沒有它就會逐項擋下結案。內容依序是：

1. 每個 change 封存後的 `tasks.md` 的 checkbox 行，照原樣抄；沒有 change 的 issue 改抄 Implementation Plan 的項目與最終狀態。
2. 〈Strategy〉裡沒有任何 task 對應的項目，各寫一行：做了寫 `- [x]`；沒做寫 `- [~]`（這次跳過）或 `- [-]`（決定不做），後面附原因。

合併之後才做得到的工作（第 3 步）列在 `### Checklist` 之後的 `### After the merge`，每項一行、不帶 checkbox，寫明誰做（#665）：`/idd-close` 的 checklist gate 只看 checkbox，不會被它擋下，結案摘要再逐項寫做了沒有。〈Strategy〉裡屬於這種的項目，Checklist 寫 `- [~] … — after the merge`。沒有這種工作就不寫這一節。

只有 `idd-all` Phase 3b（Spectra tier）不寫 Checklist：它的清單在 issue 正文的 `## Current Status` > `### Tasks`。

四種寫法，不得自創第五種：`**Spec**: change <名稱>[, <名稱>…]`（這張 issue 所有封存了的 change，依時間順序）、`**Spec**: no behaviour change`、`**Spec**: third-party clone`、`**Spec**: declined by the repository owner`。這一行只寫宣告本身：屬於第 2 步 (a)–(d) 的哪一種、為什麼，寫在別行。這一行不放在 code block 裡。

## 7. verify 之後的修正

宣告 `no behaviour change` 被 verify 否決（豁免不成立的 HIGH）→ 修正就是補上規格：propose 之前先貼一則 `## Implementation Plan (fix round <k>)`，寫 `**Spec plan**: change idd-<N>-<slug>`（最新的 plan 還寫著 `no behaviour change` 時，中斷後重跑會停在第 3 步，#496），再照第 3 到 5 步建這張 issue 的第一個 change `idd-<N>-<slug>`，封存後新的 Implementation Complete 改宣告 `change <名稱>`。

修正新增或修改了 requirement → 再建一個 change，名稱就是 `idd-<N>-fix<k>`（k 是 verify 的輪數，不加 slug）。propose 之前先貼一則 `## Implementation Plan (fix round <k>)`，寫 `**Spec plan**: change idd-<N>-fix<k>`，讓中途斷掉的修正輪重跑時接得上（這一輪決定不修的列也寫在這則 plan，見 [`fix-rounds.md`](fix-rounds.md)，#894）；走第 3 步的輕量形式，在下一輪 verify 之前照第 5 步封存，新的 Implementation Complete 列出這張 issue 的所有 change。requirement 與 Example 已經有、只是測試沒寫對 → 只補測試。Blocking 的修正要留下一條寫出該性質的 requirement、Example，以及一個在修正前的 commit 上會失敗的測試。

**Blocking 屬於輸入處理類時，再加一個隨機測試（#642）。** 輸入處理類是封閉列舉，只有這四種，不得依性質相似類推：解析器（把文字或位元組讀成結構）、產生器（由結構產生文字或程式碼）、文字轉換（改寫、插入標記、跳脫、正規化）、序列化與反序列化。Blocking 的缺陷是「某些輸入讓輸出壞掉」，而且修正改到的程式屬於這四種之一時，修正除了上面那個測試，還要附一個三項都成立的測試：

1. 輸入隨機產生，種子固定；失敗時印出種子與那一筆輸入。對一份固定底稿做窮舉不算：底稿沒有的形狀永遠測不到。
2. 走真正的入口：使用者或呼叫端實際進入的那個函式或指令，不是內部的 helper。
3. 判準是輸出的結構性質（能解析、成對的標記配得起來、數量相符），不是與手寫的期望值比對。

這個測試要在修正前的 commit 上失敗、修正後通過；通過之後才回 `idd-verify`，新的 Implementation Complete 寫出它的位置、筆數與種子。不屬於這四種的 Blocking 不加這一條。理由：一輪 verify 約一百多萬 token，幾秒的隨機測試找得到的缺陷不該留給它；verify 照跑，檢查範圍不變。
