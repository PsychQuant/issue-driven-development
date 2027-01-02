# Unattended contract — setter / detector / cleanup（#123, v2.92.0+）

> **Normative**：跨 skill（含跨 plugin）判定「本 session 是否處於 unattended orchestration」的唯一可靠契約。TTY heuristic（`[ ! -t 0 ]`）在 Claude Code harness 內恆真（Bash tool 永無 TTY，#222 實證），**不得**作為 attended/unattended 判別依據——只在 standalone CLI（真 terminal）場景可作輔助訊號。

## 訊號（優先序）

1. **State file** `.claude/.idd/state/unattended.json`（primary，harness 內跨 tool-call 持久）
   - Schema：`{"active":true,"by":"idd-all","started_at":"<UTC ISO8601>"}`
   - **TTL 24h**：`started_at` 超齡或檔案損毀 → 視為 stale，偵測方警告 + 自動清除 + 判 ATTENDED（crashed orchestrator 不得讓後續 attended session 永久誤判）
2. **Env var** `IDD_ALL_UNATTENDED=1`（compat layer — 給真 subprocess 的 hand-off，如 idd-all 內部啟動 harness-devtools `plugin-update` 時在命令列前綴）。Bash tool 的 fresh-shell 特性使它無法跨 tool call 存活——僅限單一命令列生命週期。

## 三方責任

| 角色 | 責任 | 載體 |
|------|------|------|
| **Setter** | `INTERACTION=unattended` 解析成立時 `mark_unattended`；對 subprocess 呼叫在命令列前綴 env var | `idd-all` Phase 0.5（chain 模式由 `idd-all-chain` Phase 0 代行）|
| **Detector** | 一律經 `scripts/lib/unattended-state.sh` 的 `is_unattended <repo_root>`（env var 先、file 次、TTL 防呆內建）；不得自行 grep 檔案或檢查 TTY。skill 可能從別的資料夾啟動時用 `is_unattended_for <這次工作的資料夾>`：那個資料夾、它所在 repo 的頂層、目前的資料夾與它的頂層，任何一處有訊號就算（#422） | `idd-clarify` Step 4.8.A 與 Step 6.5、`idd-diagnose` Step 0.5（#422）、`idd-issue` Stage 4.5、`references/spec-wrapper.md` 第 3 步（#480）、IC_R011 checkpoint、（跨 plugin）harness-devtools Phase 0.5 讀 env var 即可 |
| **Cleanup** | Phase 6 terminal report 與 Action items 之後 + **每一條 abort path** `clear_unattended`；`idd-all` 的 Phase 6 經 `close-stage.py reset --finish yes` 清，帶這次 run 的 `--run-id`，不清取代它的 run 的標記；還沒跑到 Step 0.7 就停下的 run 沒有紀錄，只用 `clear_unattended` 清自己寫的標記（#620） | `idd-all` / `idd-all-chain` |

## Helper API（`scripts/lib/unattended-state.sh`）

```bash
. "$CLAUDE_PLUGIN_ROOT/scripts/lib/unattended-state.sh"
mark_unattended "$CWD" "idd-all"    # setter
is_unattended "$CWD" && echo un     # detector（exit 0 = unattended）
is_unattended_for "$CWD" && echo un # 同一個判定，session 可能在別的資料夾（#422）
clear_unattended "$CWD"             # cleanup
```

`mark_unattended` 寫入之前先讓 git 忽略 `.claude/.idd/state/`（本機的 `info/exclude`，#564），所以目標 repo 不必自己有這條規則。`.claude/` 寫不進去時（例如 Bash 沙箱），標記寫在這個工作樹自己的 git 目錄（`<git dir>/idd-unattended.json`），`is_unattended` 與 `clear_unattended` 都認得它（#404）。兩個地方都寫不進去才回 1 並印一行：run 照常往下走，那一行寫進最後的 Action items。

測試：`scripts/tests/unattended-state/test.sh`（9 斷言：mark/clear/env-compat/stale-TTL/corrupt）。

## Cross-plugin 對接（harness-devtools #60 detector）

harness-devtools 的 `plugin-update` Phase 0.5 讀 **env var**——idd-all 呼叫它時以 `IDD_ALL_UNATTENDED=1 <cmd>` 前綴滿足（本契約第 2 訊號）。harness-devtools 側文件 cross-reference 的更新屬 psychquant-claude-plugins repo（#123 Residue）。

## 判成有人在場，但沒有人能回答（#422）

兩個訊號都沒有時一律判成有人在場。這個判定的前提是**啟動 skill 的那一方能看到選項框並回答**。由別的 agent 或 subagent 代跑的 `/idd-diagnose`、`/idd-clarify`、`/idd-issue`，如果沒有設訊號，也會被判成有人在場而發問，卻沒有人回答。

- 有人在場的 run 不給 agent 任何訊號：會發問的 skill 由主 agent 自己跑（[`parallel-orchestration.md`](parallel-orchestration.md#dispatch-model)，#515）。
- run 本身無人值守時，代跑的一方負責設訊號：prompt 或 args 帶 `UNATTENDED MODE` directive，啟動真的 subprocess 時改在同一條命令列前綴 `IDD_ALL_UNATTENDED=1`。有些 bash 區塊只讀標記，讀不到 directive，所以在自己的資料夾（例如另一個 clone）工作的 agent 先在那裡 `mark_unattended`，做完先交回那裡的 `Not sent:` 各行，再 `clear_unattended`。與 run 共用的資料夾只由 run 設標記，再設一次會清空 `Not sent:` 的清單。
- 沒有設訊號時，`/idd-clarify` Step 6.5 與 `/idd-diagnose` Step 0.5 發問之後沒有得到回答，或 `AskUserQuestion` 用不了，那幾列當作選了「稍後」：維持未回答，`/idd-diagnose` 拒絕。不設等待時限，也不代答。
- 所以判錯的代價是停下來，不會是帶著沒回答的問題往下走。

怎麼問見 [`clarity-questions.md`](clarity-questions.md)。

## Not sent（#483）

無人值守的 run 遇到要先問人才能送出的貼文時，那一則不送出，run 照常往下走，最後的報告列一行。「要先問人」是封閉列舉，只有這兩種，不得依性質相似類推：

| # | 情況 | 依據 |
|---|------|------|
| 1 | `enforce` 等級的隱私自審找到要遮蔽的內容 | `rules/privacy-scrubbing.md`〈ENFORCE = block-with-diff〉：使用者確認之前不送出 |
| 2 | reply 的內容來自使用者貼上的外部文字（`points-from=user-pasted`） | 同檔〈Reply layer-3 payload tier floor〉：要使用者明確同意 |

做法：

- 不送出。不把等級報成已審來通過 `--scrub-attested`，不改報較低的等級，不改走 raw `gh`。
- 記一行：`. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/unattended-state.sh" && record_not_sent "$CWD" "<動作與對象，例如 comment on #12>" "<上表的哪一種>"`。這一行不放貼文的內容。
- 繼續下一步。後面的步驟若要用到這一則（例如它的網址），照那個步驟自己的失敗處理走。
- `idd-all`（Phase 6）與 `idd-all-chain`（Phase 4）在清理之前印出 `list_not_sent "$CWD"` 的每一行。這份清單與 unattended 旗標同生命週期：`mark_unattended` 清空，`clear_unattended` 刪除。

不在本節範圍：

- `gh-egress.sh` 的其他拒絕（結束碼 10 到 15）是內容或引數要修，照各 skill 原本的處理。
- 雲端 session 的結束碼 16、17 照 `idd-all`〈雲端〉的 show-first 清單處理（#778），本節不改。
- attended 的 run 照原本的規則問人。
