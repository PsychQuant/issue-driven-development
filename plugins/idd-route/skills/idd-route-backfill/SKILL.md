---
name: idd-route-backfill
description: |
  一次性 seed routing-stats.jsonl — 從 GH 歷史 verify comments 數出 blocking / medium / low findings，每張跑過 verify 的已關 issue 寫一筆過去資料；complexity、round_trips、outcome 是固定值，不是從留言讀的。先試算筆數，使用者同意才寫入。
  Cold start 救星：新 marketplace 跑 idd-diagnose 就有資料推薦（只限 Simple 的小改動）、不只 static heuristic。
  Use when: 新 repo 第一次裝 idd-route；已有歷史 verify comments 但都在 GH issue 上沒寫進 stats.jsonl；想補做之前手動 verify 的記錄。
  防止的失敗：永遠在 cold start fallback；過去手動 verify 的 30 個 outcome 都浪費掉。
argument-hint: "<owner/repo> <repo-path> [--since 2026-04-01]"
allowed-tools:
  - Bash(${CLAUDE_PLUGIN_ROOT}/bin/idd-route-wrapper.sh:*)
  - Bash(realpath:*)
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

# The line was left as it is: no limit.
case "$SINCE" in '<'*) SINCE='' ;; esac

STOP=''
if ! [[ "$GH_REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then STOP="GH_REPO is not owner/repo: $GH_REPO"
elif [ ! -d "$REPO_PATH" ]; then STOP="REPO_PATH is not a folder: $REPO_PATH"
elif [ -n "$SINCE" ] && ! [[ "$SINCE" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then STOP="SINCE is not YYYY-MM-DD: $SINCE"
elif [ "$DRY_RUN" != yes ] && [ "$DRY_RUN" != no ]; then STOP="DRY_RUN is neither yes nor no: $DRY_RUN"
fi
[ -z "$STOP" ] || { echo "idd-route backfill: not run: $STOP" >&2; exit 1; }

STATS=$(realpath "$REPO_PATH")/.claude/.idd/routing-stats.jsonl
[ "$DRY_RUN" = yes ] || DRY_RUN=''

"${CLAUDE_PLUGIN_ROOT}/bin/idd-route-wrapper.sh" backfill \
  --repo "$GH_REPO" \
  --stats-file "$STATS" \
  ${SINCE:+--since="$SINCE"} \
  ${DRY_RUN:+--dry-run}
```

1. 第一次照 `DRY_RUN='yes'` 跑，什麼都不寫。把 `backfilled`（會寫入的筆數）與三個 `skipped_` 的筆數告訴使用者，附上〈Agent 欄的意思〉的那兩點。
2. `backfilled` 大於 0 才用 AskUserQuestion 問要不要寫入。同意就把 `DRY_RUN` 改成 `'no'`、其他值不變，再跑一次；不同意就結束。

### 跑到時限還沒有輸出

v0.3.0 有一個缺陷：一張 issue 的留言加起來超過 64 KB（`gh` 印出來的大小）時，它和自己叫起來的 `gh` 互相等待，永遠不會結束，也不印任何東西，試算也一樣。筆數最後才印，所以看不出停在哪一張。這時：

- 停掉還在跑的那個指令，告訴使用者這個原因（也可能只是 issue 多、還沒跑完）。不要照原樣再跑一次：會停在同一個地方。
- 繞過的方法只有一個：用 `--since` 給一個日期，比那張留言很長的 issue 關閉的那一天晚。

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
- **skipped_no_verify**: 沒有一則留言讀得成 verify report（過舊格式 / 手寫亂寫 / 沒有跑過 verify）
- **skipped_unparseable**: v0.3.0 永遠是 0，讀不成的都算在 `skipped_no_verify`

跑完建議跟 `/idd-route:stats` 確認 bucket 看起來合理。

回報結果時附這一行：`回填的 Complexity 是對照值：這個版本不讀 Diagnosis，每一筆都寫 Simple`。

## 解析規則

v0.3.0 從每張 issue 最後一則讀得成 verify report 的留言抓這些：

- **Blocking / Medium / Low**: 數 findings 表的 Severity 欄。`P1`、`BLOCKING` 算 blocking，`P2`、`MEDIUM` 算 medium，`P3`、`LOW` 算 low；`HIGH` 與 `CRITICAL` 不計入，所以回填的 blocking 可能比實際少
- **Follow-up**: 數最後一欄（Action）寫 `Follow-up` 的列

其餘不是從留言讀的：

- **Agent**: 只看 PR 的 branch 名稱是不是 codex 的。branch 名稱說不出是哪個 Claude 模型，所以其他的一律是預設值，不是查到的模型；見下方〈Agent 欄的意思〉
- **Complexity**: 一律是 `--default-complexity` 的值；這個 skill 不傳它，所以是 `Simple`。盡力而為的對照值，不是 gate 的判定，見下方〈Complexity 欄的意思〉
- **Round trips**: 一律是 1，不數跑過幾輪
- **Outcome**: 一律是 `merged`，不看 PR 有沒有合併
- **Scope**: 一律是 0 行，所以都落在 `small` 那一格

詳細 regex 見 `Sources/IDDRoute/Logic/BackfillParser.swift` in `PsychQuant/idd-route-swift`。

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
