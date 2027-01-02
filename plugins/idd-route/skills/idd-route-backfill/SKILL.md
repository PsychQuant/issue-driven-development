---
name: idd-route-backfill
description: |
  一次性 seed routing-stats.jsonl — 從 GH 歷史 verify comments 數出 blocking / medium / low findings，每張留言看起來跑過 verify 的已關 issue 寫一筆過去資料；agent 名稱、complexity、round_trips、outcome 是固定值，不是從留言讀的。先試算筆數，使用者同意才寫入。
  Cold start 救星：新 marketplace 跑 idd-diagnose 就有資料推薦（只限 Simple 的小改動）、不只 static heuristic。
  Use when: 新 repo 第一次裝 idd-route；已有歷史 verify comments 但都在 GH issue 上沒寫進 stats.jsonl；想補做之前手動 verify 的記錄。
  防止的失敗：永遠在 cold start fallback；過去手動 verify 的 30 個 outcome 都浪費掉。
argument-hint: "<owner/repo> <repo-path> [--since 2026-04-01]"
allowed-tools:
  - Bash(${CLAUDE_PLUGIN_ROOT}/bin/idd-route-wrapper.sh:*)
  - Bash(realpath:*)
  - Bash(gh issue list:*)
  - Read
  - AskUserQuestion
---

# /idd-route:backfill — Seed routing-stats from GH history

Thin skill — `idd-route-wrapper.sh backfill ...` 直接 forward。

## 參數

- `gh_repo`（必填）— 例如 `PsychQuant/che-word-mcp`，要掃哪個 repo 的 verify comments
- `repo_path`（必填）— 對應的 local repo 根目錄（決定 stats.jsonl 寫到哪裡）
- `--since YYYY-MM-DD`（可選）— 只看這一天以後關的 issue；沒有給就不限。不論有沒有給，一次最多看 200 張

## Execution

把開頭的值換成這次的參數（單引號包住，值裡的 `'` 寫成 `'\''`；路徑寫完整，`~` 在單引號裡不會展開）。沒有給 `--since` 時那一行不必改。Bash 呼叫的 timeout 給 600000（10 分鐘）：每張 issue 最多問 GitHub 兩次。

```bash
GH_REPO='<owner/repo>'
REPO_PATH='<repo_path>'
SINCE='<since>'
DRY_RUN='yes'   # only count; no (write) only after the user has seen the counts and agreed

# The line was left as it is: no limit. (In two pieces, so that a replacement of the placeholder leaves this line alone.)
case "$SINCE" in '<'"since>") SINCE='' ;; esac

STOP=''
if ! [[ "$GH_REPO" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*/[A-Za-z0-9_.-]+$ ]] || [[ "$GH_REPO" == */. || "$GH_REPO" == */.. ]]; then STOP="GH_REPO is not owner/repo"
elif [[ "$REPO_PATH" != /* ]] || [ ! -d "$REPO_PATH" ]; then STOP="REPO_PATH is not the full path of a folder"
elif ! REPO_PATH=$(realpath "$REPO_PATH" 2>/dev/null); then STOP="REPO_PATH could not be resolved by realpath"
elif [ -n "$SINCE" ] && ! [[ "$SINCE" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then STOP="SINCE is not YYYY-MM-DD"
elif [ "$DRY_RUN" != yes ] && [ "$DRY_RUN" != no ]; then STOP="DRY_RUN is neither yes nor no"
fi
[ -z "$STOP" ] || { echo "idd-route backfill: not run: $STOP" >&2; exit 1; }

STATS="$REPO_PATH/.claude/.idd/routing-stats.jsonl"
[ "$DRY_RUN" = yes ] || DRY_RUN=''

"${CLAUDE_PLUGIN_ROOT}/bin/idd-route-wrapper.sh" backfill \
  --repo "$GH_REPO" \
  --stats-file "$STATS" \
  ${SINCE:+--since="$SINCE"} \
  ${DRY_RUN:+--dry-run}
```

1. 第一次照 `DRY_RUN='yes'` 跑，什麼都不寫。把 `backfilled`（會寫入的筆數）與三個 `skipped_` 的筆數告訴使用者，附上〈Agent 欄的意思〉的那兩點，以及這三點（見〈解析規則〉）：
   - 除非報告用 `P1` 或 `BLOCKING`，紀錄的分數是最高的 1.0：一個 agent 有 5 筆、而且都是這樣的紀錄時，小的 `Simple` issue 的推薦上，別的 agent 最多與它同分。滿 5 筆之後，這種 issue 也不再看 global 的紀錄。codex 的回填紀錄不影響推薦：寫的是舊名稱，不在候選裡。
   - 每張 issue 讀的是最後一則看起來像 verify report 的留言（內文有 `Verify:`、`Verify Report` 或 `Verify (via PR` 就算），Closing Summary 與 PR 模式的指標留言也算，所以有些紀錄的數字不是 verify report 的。
   - 執行檔不看留言是誰寫的：公開的 repo 裡，任何帳號的留言都可能取代真的報告。
2. `backfilled` 大於 0 才用 AskUserQuestion 問要不要寫入；問句寫出掃的 repo（`GH_REPO`）與要寫的檔案（`stats_file`）。同意就把 `DRY_RUN` 改成 `'no'`、其他值不變，再跑一次；不同意就結束。
3. 結束碼不是 0，或指令被停掉時，把印出的訊息告訴使用者，不當成 0 筆（找不到 `gh` 時也會印 `"backfilled": 0`）。`DRY_RUN='no'` 的那一次可能已經寫入一部分；再跑時會跳過已寫的。

### 跑到時限還沒有輸出

v0.3.0 有一個缺陷：一張 issue 的留言加起來超過 64 KB（`gh` 印出來的大小）時，它和自己叫起來的 `gh` 互相等待，永遠不會結束，也不印任何東西，試算也一樣。筆數最後才印，所以看不出停在哪一張。這時：

- 停掉還在跑的那個指令，告訴使用者這個原因（也可能只是 issue 多、還沒跑完）。不要照原樣再跑一次：會停在同一個地方。
- 繞過的方法只有一個：用 `--since` 給一個日期，比這些 issue 裡最晚關閉的那一天還晚。日期越晚，能回填的越少。
- 這樣的 issue 可能有好幾張。執行檔讀的是 `gh issue list --repo '<owner/repo>' --state closed --limit 200 --json number,closedAt` 列出的那些，給了日期就再加 `--search 'closed:>=<日期>'`。對列出的每一張跑 `gh api 'repos/<owner/repo>/issues/<N>/comments' --paginate | wc -c`，大於 65536 的就是。選好日期之後，用那個日期的清單再核對一次。`gh api` 也能寫入 GitHub，所以不在 `allowed-tools` 裡，每一次都可能要使用者同意。

要修的是執行檔（`PsychQuant/idd-route-swift`），不要自己包一層 `gh` 把輸出變短。

## 輸出

```json
{
  "backfilled": 23,
  "dry_run": true,
  "skipped_existing": 5,
  "skipped_no_verify": 12,
  "skipped_unparseable": 0,
  "stats_file": "/path/to/routing-stats.jsonl",
  "total_scanned": 40
}
```

## 解讀

- **backfilled**: 新加的 records；`dry_run` 是 `true` 時是會加的筆數，還沒有寫入
- **skipped_existing**: 已在 jsonl（idempotent — 重跑不重複）
- **skipped_no_verify**: 沒有一則留言有〈解析規則〉的那三種字樣
- **skipped_unparseable**: v0.3.0 永遠是 0，讀不成的都算在 `skipped_no_verify`

跑完可以用 `/idd-route:stats` 看每個 agent 現在有幾筆。回填的紀錄在那裡一定是 `Simple`、`small`、1 輪、`merged`，所以那兩個表看不出這些紀錄對不對。

回報結果時附這一行：`回填的 Complexity 是對照值：這個版本不讀 Diagnosis，每一筆都寫 Simple`。

## 解析規則

v0.3.0 只看內文：每張 issue 最後一則有 `Verify:`、`Verify Report` 或 `Verify (via PR` 的留言就當成 verify report，不看標題，也不看留言是誰寫的。所以：

- Closing Summary 提到 `Verify:` 時，讀的是它，不是前面真的報告。
- 以 PR 驗證的 issue 上只有指標留言，報告在 PR 上，讀出來全部是 0。
- 公開的 repo 裡，任何帳號在已關的 issue 留一則這樣的留言，就取代真的報告。

從那一則留言抓這些：

- **Blocking / Medium / Low**: 數 findings 表的 Severity 欄。`P1`、`BLOCKING` 算 blocking，`P2`、`MEDIUM` 算 medium，`P3`、`LOW` 算 low。`HIGH` 與 `CRITICAL` 不計入，而現在的報告用的是這兩個，所以 blocking 是 0
- **Follow-up**: 數最後一欄（Action）寫 `Follow-up` 的列

其餘不是從留言讀的：

- **Agent**: 只看 PR 的 branch 名稱是不是 codex 的。branch 名稱說不出是哪個 Claude 模型，所以其他的一律是預設值，不是查到的模型；見下方〈Agent 欄的意思〉
- **Complexity**: 一律是 `--default-complexity` 的值；這個 skill 不傳它，所以是 `Simple`。盡力而為的對照值，不是 gate 的判定，見下方〈Complexity 欄的意思〉
- **Round trips**: 一律是 1，不數跑過幾輪
- **Outcome**: 一律是 `merged`，不看 PR 有沒有合併
- **Scope**: 一律是 0 行，所以都落在 `small` 那一格

推薦的分數是 merge rate ÷（round trips ×（1 + blocking））。Outcome 與 round trips 固定，所以 blocking 是 0 的紀錄，分數就是最高的 1.0，不論那張 issue 實際跑了幾輪。

詳細規則見 `Sources/IDDRoute/Logic/BackfillParser.swift` in `PsychQuant/idd-route-swift`。

## Complexity 欄的意思（issue-driven-development#338）

目前釘住的 binary（v0.3.0）不讀 Diagnosis，也不經過 issue-driven-dev 的 `idd_parse_complexity`（`scripts/lib/actionability.sh`）：每一筆都寫 `Simple`。Diagnosis 寫的可能是 `Simple`、`Plan`、`Spectra`，也可能沒有可用的 tier，在紀錄裡分不出來。

- 這一欄只供統計，不得用它判斷 issue 能不能動、該走哪個 skill。那只看 gate 的判定（issue-driven-dev 的 `references/actionability-gate.md`）。
- binary 應有的行為：寫 `idd_parse_complexity` 給的 tier；給不出 tier 的三種結果（exit 3、4、5）寫 `unknown`，不寫 `Simple`。釘住的 binary 做到這一點之前，上面的限制都成立。
- `idd-verify` 即時寫入的紀錄不受影響：它經過 `idd_parse_complexity`，讀不出 tier 就不寫紀錄。

## Agent 欄的意思（issue-driven-development#950）

`plugin.json` 目前指定的 v0.3.0 寫的是固定的舊名稱：codex 的 branch 寫 `codex-gpt-5.5-xhigh`，其他一律寫 `claude-opus-4.7`，不論實際是哪個模型做的。

- 寫入之前告訴使用者這一點，寫完也在結果附一行：`回填的 claude-opus-4.7 是預設值，不代表實際的模型`。
- 這些紀錄會讓 `claude-opus-4.7` 成為推薦的候選（候選就是記錄過的 agent）。歷史裡用過更新的模型時，試算之後特別說明這一點，由使用者決定要不要寫入。

## 鐵律

- **Idempotent**：重跑不會 duplicate；可安全多次執行
- **One-shot**：通常跑一次就夠；後續新 verify 會自動 record，不需再 backfill
- **不修改 GH issues**：只讀，不寫 GitHub
