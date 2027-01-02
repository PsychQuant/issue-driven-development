# Milestone-first cross-cluster tracking (#83)

**用 GitHub 原生的 milestone 追蹤跨 cluster 的工作，不要用 Epic issue。**

## 由來

2026-05-12 的 dogfood session（`PsychQuantHsu/psychophysical_representations`），使用者一句話切開了一個卡住的 pattern：

> 「還是你可以創 milestone 來追蹤」

當時的處境是：有一組互相關聯的 issue 要一起追，直覺做法是開一張 Epic issue 當母票。但 Epic 跑 IDD lifecycle **不合適** —— 它沒有可診斷的 root cause、沒有可實作的 scope、沒有可驗證的完成條件，於是每一個 IDD phase 套在它身上都是空轉。

## 為什麼 Epic issue 是 anti-pattern

IDD 的每個 artifact 都預設它的 issue 有一個**單一可交付物**：

| Phase | 對 Epic 的意義 |
|---|---|
| `diagnose` | 沒有單一 root cause 可查 —— 診斷會退化成「列出子票」 |
| `implement` | 沒有東西可實作，scope guard 無從判斷越界 |
| `verify` | 沒有 diff 可驗；6-AI ensemble 對它是 dead weight |
| `close` | closing summary 的五段式（Problem / Root Cause / Solution / Verification / Changes）全部填不出實質內容 |

結果是 Epic 卡在 `diagnosed` 或被迫寫一份空洞的 lifecycle 紀錄，而它真正的功能（「這幾張要一起完成」）根本不需要 lifecycle。

## SOP

1. **建 milestone，不建 Epic issue。** 標題就是那組工作的名字，description 寫「完成條件」（不是子票清單 —— 清單由 GitHub 自動維護）。
2. **子票照常各自跑完整 IDD lifecycle。** 它們是真的 issue，有 root cause、有 diff、有 verify。
3. **`gh issue edit <N> --milestone "<name>"`** 把子票掛上去。新建時用 `gh issue create --milestone`。
4. **進度用 GitHub 自己的計數**（`gh api repos/{o}/{r}/milestones` 的 `open_issues` / `closed_issues`），不要人工維護一份會過期的 checklist。
5. **milestone 關閉 = 那組工作完成**，不需要也不應該有一份「Epic 的 closing summary」—— 每張子票已經各自留了自己的。

## 什麼時候仍該用 issue 而非 milestone

- **cluster PR**：多張 issue 共用一個 PR 時走 `idd-implement #A #B #C --pr`，那是 PR 層的分組，與 milestone 正交（兩者可以並用）。
- **north-star / tracker**：需要敘述性脈絡（為什麼這條線存在、目前的假設是什麼）而不只是計數時，`tracking` phase 的 issue 仍是對的工具（v2.82.0+ #179）。milestone 只有標題與描述，承載不了論述。

- **`idd-issue --bundle-mode` 的 Epic**（#357）：它是 tracker，不是這份文件反對的那種「跑 lifecycle 的 Epic」。它承載 milestone 表達不了的兩件事：task list 的進度，以及 ordered 模式裡 children 的先後順序；`/idd-all #<epic>` 也靠它接 children（#457）。建立時正文第一行就是 `**Phase**: tracking`。

判準：**要計數就用 milestone，要論述與排序就用 tracker issue。** 兩者都不該跑 diagnose / implement / verify。

## Tracker 怎麼被認出來、誰會跳過它（#357）

規則只有一份，在 `scripts/lib/tracker.py`。以下是封閉列舉，只有這兩個訊號，不得依性質相似類推第三個：

1. issue 帶 `north-star` 或 `epic` label（不分大小寫；`epic-candidate` 這種只是包含那個字的 label 不算）。
2. 正文在 GitHub 渲染後，code block 之外的第一個 `Phase` 行是 `tracking`。

第二個訊號是為了沒有 `epic` label 的 repo：bundle handler 只在 repo 有那個 label 時才帶（#356），所以 Epic 可能一個 label 都沒有。

開工的 skill 在建任何東西之前都問 `scripts/tracker-check.py check --repo <owner/repo> <N>…`，不是以 0 結束就停下那一張：

| 誰 | 什麼時候問 |
|---|---|
| `/idd-all #N`（含 `--in-chain`） | Step 0.4，知道 issue 號之後、建 branch 與寫任何標記之前。是 epic 而 chain 開著時不停下：epic 自己不診斷、不實作，只解它還開著的 children（`scripts/chain-queue.py epic`，#457）。north-star roadmap 一律停下 |
| `/idd-all` 的 rest 模式 | 排 queue 時由 `rest-queue.py` 歸為 `tracker` 類，不交出；交出後的每一張仍過 Step 0.4 |
| `/idd-diagnose` | Step 0.4，在 Clarity gate 與任何寫入之前；直接呼叫也一樣 |
| `/idd-implement` | Step 0.34，在 actionability gate、tree-lock、建 branch 之前 |
| `/idd-verify` | 使用者指名 issue 時，在啟動 reviewer 之前；只給 `--pr` 時不問 |

結束碼是封閉列舉：`0` 都不是 tracker；`3` 至少一張是 tracker；`1` 有一張讀不到（與 tracker 同樣停下）；`2` 用法錯誤。tracker 的那一行會寫出 children 結案了幾張、哪幾張還開著；children 是正文 task list 裡以 issue 號開頭的項目（`- [ ] #12`）。

**收尾**：tracker 只有一個動作，就是結案，而且在 children 都結案之後。全部結案時 `tracker-check.py` 的那一行會寫明可以用 `/idd-close` 結案；它不自動結案。
