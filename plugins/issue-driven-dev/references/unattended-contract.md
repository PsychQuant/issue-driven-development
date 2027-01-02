# Unattended contract — setter / detector / cleanup（#123, v2.92.0+）

> **Normative**：跨 skill（含跨 plugin）判定「本 session 是否處於 unattended orchestration」的唯一可靠契約。TTY heuristic（`[ ! -t 0 ]`）在 Claude Code harness 內恆真（Bash tool 永無 TTY，#222 實證），**不得**作為 attended/unattended 判別依據——只在 standalone CLI（真 terminal）場景可作輔助訊號。

> **標記的意思（#918）**：「不要停在原地等人」，不是「沒有人在場」。`/idd-all` 的每一個 run 都寫它，PR 與 direct-commit 都一樣，不論有沒有人在看。

## 兩種讀到標記的情況（#918）

| 情況 | 怎麼分 | 要問人的時候 |
|------|--------|--------------|
| `/idd-all` 的 run | args 帶 `UNATTENDED MODE` directive，而且 `scripts/run-questions.py active` 回 0：這個 session 有進行中的問題清單（兩項一起判斷用 `idd_in_run`，見下） | 登記到清單（`ask --site … --issue …`）、把問題印出來、照預設往下走；只在需要答案的那一步等一次（`wait`）。`AskUserQuestion` 與 `EnterPlanMode` 由 hook 擋下 |
| 沒有清單的 run：`/idd-all-chain`、別的 agent 代跑 | `active` 回 4 | 照各 skill 原本的無人值守規則：不問、記下來、不代答 |

清單還開著、而 skill 沒有帶 directive，有兩種可能：清單是被中斷的 run 留下的，使用者現在自己叫這個 skill；或 run 還在跑，那一行在半路掉了。程式分不出來，所以 `idd_in_run no <資料夾>` 回 3，什麼都不結束，印出怎麼做；skill 停在那裡，不開選項框。跑 skill 的模型知道是誰叫的：run 的步驟叫的，補上 directive 再跑；使用者叫的，跑 `idd_end_leftover <資料夾>`（結束那一份，並拿掉那個 run 在這個資料夾留下的標記）再跑，skill 照常問人；也不知道，就告訴使用者。

問題清單讀不到時不當作「沒有問題」：不合併、不推送、不送出。規格：`openspec/specs/run-questions/spec.md`。

## 訊號（優先序）

1. **State file** `.claude/.idd/state/unattended.json`（primary，harness 內跨 tool-call 持久）
   - Schema：`{"active":true,"by":"idd-all","started_at":"<UTC ISO8601>"}`
   - **TTL 24h**：`started_at` 超齡或檔案損毀 → 視為 stale，偵測方警告 + 自動清除 + 判 ATTENDED（crashed orchestrator 不得讓後續 attended session 永久誤判）
2. **Env var** `IDD_ALL_UNATTENDED=1`（compat layer — 給真 subprocess 的 hand-off，如 idd-all 內部啟動 harness-devtools `plugin-update` 時在命令列前綴）。Bash tool 的 fresh-shell 特性使它無法跨 tool call 存活——僅限單一命令列生命週期。

## 三方責任

| 角色 | 責任 | 載體 |
|------|------|------|
| **Setter** | 每個 run 開始時 `mark_unattended`，兩條 path 都寫（#918）；對 subprocess 呼叫在命令列前綴 env var | `idd-all` Phase 0.5（chain 模式由 `idd-all-chain` Phase 0 代行）|
| **Detector** | 一律經 `scripts/lib/unattended-state.sh` 的 `is_unattended <repo_root>`（env var 先、file 次、TTL 防呆內建）；不得自行 grep 檔案或檢查 TTY。skill 可能從別的資料夾啟動時用 `is_unattended_for <這次工作的資料夾>`：那個資料夾、它所在 repo 的頂層、目前的資料夾與它的頂層，任何一處有訊號就算（#422） | `idd-clarify` Step 4.8.A 與 Step 6.5、`idd-diagnose` Step 0.5（#422）、`idd-issue` Stage 4.5、`references/spec-wrapper.md` 第 3 步（#480）、IC_R011 checkpoint、（跨 plugin）harness-devtools Phase 0.5 讀 env var 即可 |
| **Cleanup** | Phase 6 terminal report 與 Action items 之後 + **每一條 abort path** `clear_unattended`；`idd-all` 的 Phase 6 經 `close-stage.py reset --finish yes` 清，帶這次 run 的 `--run-id`，不清取代它的 run 的標記；還沒跑到 Step 0.7 就停下的 run 沒有紀錄，只用 `clear_unattended` 清自己寫的標記（#620） | `idd-all` / `idd-all-chain` |

## Helper API（`scripts/lib/unattended-state.sh`）

```bash
. "$CLAUDE_PLUGIN_ROOT/scripts/lib/unattended-state.sh"
mark_unattended "$CWD" "idd-all"    # setter
is_unattended "$CWD" && echo un     # detector（exit 0 = unattended）
is_unattended_for "$CWD" && echo un # 同一個判定，session 可能在別的資料夾（#422）
clear_unattended "$CWD"             # cleanup
idd_in_run yes "$CWD"               # 這個 skill 是不是由有問題清單的 run 呼叫的（#918）；第一個值是 args 有沒有帶 directive；回 3 就停下，照它印的做
idd_end_leftover "$CWD"             # 知道那個 run 已經中斷時：結束它的清單，拿掉它的標記（#918）
```

`mark_unattended` 寫入之前先讓 git 忽略 `.claude/.idd/state/`（本機的 `info/exclude`，#564），所以目標 repo 不必自己有這條規則。`.claude/` 寫不進去時（例如 Bash 沙箱），標記寫在這個工作樹自己的 git 目錄（`<git dir>/idd-unattended.json`），`is_unattended` 與 `clear_unattended` 都認得它（#404）。兩個地方都寫不進去才回 1 並印一行：run 照常往下走，那一行寫進最後的 Action items。

測試：`scripts/tests/unattended-state/test.sh`（9 斷言：mark/clear/env-compat/stale-TTL/corrupt）。

## Cross-plugin 對接（harness-devtools #60 detector）

harness-devtools 的 `plugin-update` Phase 0.5 讀 **env var**——idd-all 呼叫它時以 `IDD_ALL_UNATTENDED=1 <cmd>` 前綴滿足（本契約第 2 訊號）。harness-devtools 側文件 cross-reference 的更新屬 psychquant-claude-plugins repo（#123 Residue）。

## 判成有人在場，但沒有人能回答（#422）

這一節說的是不在 `/idd-all` 的 run 裡的情況。兩個訊號都沒有時一律判成有人在場。這個判定的前提是**啟動 skill 的那一方能看到選項框並回答**。由別的 agent 或 subagent 代跑的 `/idd-diagnose`、`/idd-clarify`、`/idd-issue`，如果沒有設訊號，也會被判成有人在場而發問，卻沒有人回答。

- 代跑的一方負責設訊號：同一條命令列前綴 `IDD_ALL_UNATTENDED=1`，或 `mark_unattended`；只能傳文字時，帶 `UNATTENDED MODE` directive。
- 沒有設訊號時，`/idd-clarify` Step 6.5 與 `/idd-diagnose` Step 0.5 發問之後沒有得到回答，或 `AskUserQuestion` 用不了，那幾列當作選了「稍後」：維持未回答，`/idd-diagnose` 拒絕。不設等待時限，也不代答。
- 所以判錯的代價是停下來，不會是帶著沒回答的問題往下走。

怎麼問見 [`clarity-questions.md`](clarity-questions.md)。

## Not sent（#483）

沒有問題清單的無人值守 run 遇到要先問人才能送出的貼文時，那一則不送出（`/idd-all` 的 run 先登記成問題，沒人同意才算不送出，#918），run 照常往下走，最後的報告列一行。「要先問人」是封閉列舉，只有這兩種，不得依性質相似類推：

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
- 人自己直接跑的 skill 照原本的規則問人。
