---
name: idd-route-backfill
description: |
  一次性 seed routing-stats.jsonl — 從 GH 歷史 verify comments 解析 (agent, complexity, blocking findings, round_trips) 寫成過去資料。
  Cold start 救星：新 marketplace 跑 idd-diagnose 馬上有資料推薦、不只 static heuristic。
  Use when: 新 repo 第一次裝 idd-route；已有歷史 verify comments 但都在 GH issue 上沒寫進 stats.jsonl；想補做之前手動 verify 的記錄。
  防止的失敗：永遠在 cold start fallback；過去手動 verify 的 30 個 outcome 都浪費掉。
argument-hint: "<owner/repo> <repo-path> [--since 2026-04-01]"
allowed-tools:
  - Bash(${CLAUDE_PLUGIN_ROOT}/bin/idd-route-wrapper.sh:*)
  - Bash(realpath:*)
  - Bash(gh:*)
  - Read
  - AskUserQuestion
---

# /idd-route:backfill — Seed routing-stats from GH history

> **NOTE — v0.1.0 status**: `backfill` command ships in `idd-route-swift` v0.3.0 (P2 of the plan).
> 在 binary v0.3.0 之前這個 skill 會回 "command not found"。
> 解法：等 P2 ship 後再跑，或先靠 `/idd-route:recommend` 的 static heuristic fallback 過渡。

Thin skill — `idd-route-wrapper.sh backfill ...` 直接 forward。

## 參數

- `gh_repo`（必填）— 例如 `PsychQuant/che-word-mcp`，要掃哪個 repo 的 verify comments
- `repo_path`（必填）— 對應的 local repo 根目錄（決定 stats.jsonl 寫到哪裡）
- `--since YYYY-MM-DD`（可選）— 限制掃描時間範圍

## Execution

```bash
STATS=$(realpath "$REPO_PATH")/.claude/.idd/routing-stats.jsonl

${CLAUDE_PLUGIN_ROOT}/bin/idd-route-wrapper.sh backfill \
  --repo "$GH_REPO" \
  --stats-file "$STATS" \
  --since "${SINCE:-2026-01-01}" \
  --gh-token "$(gh auth token)"
```

## 輸出

```json
{
  "backfilled": 23,
  "skipped_existing": 5,
  "skipped_unparseable": 2,
  "stats_file": "/path/to/routing-stats.jsonl"
}
```

## 解讀

- **backfilled**: 新加的 records
- **skipped_existing**: 已在 jsonl（idempotent — 重跑不重複）
- **skipped_unparseable**: verify comment 無法解析（過舊格式 / 手寫亂寫 / non-IDD comment）

跑完建議跟 `/idd-route:stats` 確認 bucket 看起來合理。

回報結果時附這一行：`回填的 Complexity 是對照值；其中的 Simple 可能是沒有 tier 的診斷`。

## 解析規則

binary 用 regex 從 verify comment 抓：

- **Agent**: 只看 PR 的 branch 名稱是不是 codex 的。branch 名稱說不出是哪個 Claude 模型，所以其他的一律是預設值，不是查到的模型；見下方〈Agent 欄的意思〉
- **Complexity**: 從 diagnosis comment 的 `### Complexity` 區段（v2.36.0+）。盡力而為的對照值，不是 gate 的判定，見下方〈Complexity 欄的意思〉
- **Round trips**: 數 verify comments 跟 implementation commits 的 interleave
- **Blocking / Medium / Low**: 解 verify report 的 findings 表
- **Outcome**: PR merged → `merged`；issue closed without merge → `abandoned`

詳細 regex 見 `Sources/IDDRoute/Logic/BackfillParser.swift` in `PsychQuant/idd-route-swift`。

## Complexity 欄的意思（issue-driven-development#338）

binary 自己讀這個欄位，不經過 issue-driven-dev 的 `idd_parse_complexity`（`scripts/lib/actionability.sh`）。目前釘住的 binary（v0.3.0）讀不出 tier 時寫 `Simple`，所以回填紀錄的 `Simple` 有兩種可能：Diagnosis 寫的就是 `Simple`，或 Diagnosis 沒有可用的 tier。兩種在紀錄裡分不出來。

- 這一欄只供統計，不得用它判斷 issue 能不能動、該走哪個 skill。那只看 gate 的判定（issue-driven-dev 的 `references/actionability-gate.md`）。
- binary 應有的行為：`idd_parse_complexity` 給不出 tier 的三種結果（exit 3、4、5）寫 `unknown`，不寫 `Simple`。釘住的 binary 做到這一點之前，上面的限制都成立。
- `idd-verify` 即時寫入的紀錄不受影響：它經過 `idd_parse_complexity`，讀不出 tier 就不寫紀錄。

## Agent 欄的意思（issue-driven-development#950）

`plugin.json` 目前指定的 v0.3.0 寫的是固定的舊名稱：codex 的 branch 寫 `codex-gpt-5.5-xhigh`，其他一律寫 `claude-opus-4.7`，不論實際是哪個模型做的。

- 跑之前告訴使用者這一點，跑完也在結果附一行：`回填的 claude-opus-4.7 是預設值，不代表實際的模型`。
- 這些紀錄會讓 `claude-opus-4.7` 成為推薦的候選（候選就是記錄過的 agent）。歷史裡用過更新的模型時，先用 `--dry-run` 看筆數，由使用者決定要不要寫入。

## 鐵律

- **Idempotent**：重跑不會 duplicate；可安全多次執行
- **One-shot**：通常跑一次就夠；後續新 verify 會自動 record，不需再 backfill
- **不修改 GH issues**：只讀，不寫 GitHub
