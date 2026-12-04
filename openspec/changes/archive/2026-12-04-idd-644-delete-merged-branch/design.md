## Context

`/idd-all` 的 close stage（`scripts/close-stage.py run`）在確認 PR 是 `MERGED` 之後只 fetch 就回傳，不動這次 run 的 branch。〈權限〉把「刪除 branch」列為先問人，理由是刪掉的 commit 找不回來。結果是每次 PR path 的 run 結束後，遠端與本機各留一條已合併的 branch，報告列出它們等人回答。這個 repo 沒有開 GitHub 的 `delete_branch_on_merge`，遠端現有 59 條 `idd/*` branch，其中 50 條的 PR 已合併、tip 等於 PR 的 head（2026-12-04 量到）。

維護者在 #644 決定：合併之後由 `/idd-all` 預設直接刪掉這次 run 的 branch，遠端與本機都刪，做完回報。

限制：

- 擋 merge 的檢查必須與 merge 在同一個 process（規格〈Clean verify leads to merge and close〉）。刪除照同一個原則：擋刪除的檢查與刪除在同一個 process。
- 〈權限〉把任何 `--force` 列為先問人。
- `/idd-close` 在合併之後才跑，它的 Step 1.55 用已合併 PR 的 `headRefOid`，Step 1.6 與 Step 2 用 `git log --grep` 讀目前的 HEAD。
- run-state 的每個值都要求明確寫入，遺失的值是錯誤，不是放行的預設。

## Goals / Non-Goals

**Goals:**

- PR path 的 run 合併之後，不必有人回答就刪掉這次 run 的遠端與本機 branch，並在回報裡寫明刪了什麼、怎麼還原。
- 只刪「已合併、tip 等於 PR 的 head、而且是這次 run 自己的」branch；其餘情況保留並說明原因。
- 刪除的任何失敗都不改變 merge 與結案的結果。
- 執行者能讓某一次 run、或整個 repo 的 run 保留 branch。

**Non-Goals:**

- `--review`、`--in-chain`、direct-commit 與 meeting 的 run，以及 `/idd-all-chain` 的 cluster branch。
- 清理遠端既有的已合併 branch（#649）。
- PR 還開著或沒合併就關掉、tip 不同、不是這次 run 的 branch：照舊先問人。
- 保證 `refs/pull/<N>/head` 永久存在：那是 GitHub 的行為，規格只把它寫成依賴。

## Decisions

### 刪除由子命令 delete-branch 做，排在結案步驟之後

`close-stage.py` 新增子命令 `delete-branch`，`/idd-all` 的 Phase 5c 在 `/idd-close` 跑過之後呼叫它，條件是結果檔的 `status` 是 `merged`，不論結案有沒有完成。

考慮過的做法：

- `gh pr merge --delete-branch`：刪除綁進合併的指令，兩者之間做不了 tip 的檢查，刪除失敗也混進合併的結束碼。不採用。
- 在 `run_pr` 裡、合併確認之後刪：會在 `/idd-close` 之前把 clone 切到預設 branch，改變 Step 1.6 與 Step 2 讀到的 HEAD。不採用。
- 只在結案完成時刪：已合併而結案停下的 run 會留下 branch，正是 #644 要消除的情況。branch 上的每個 commit 都在 PR 的 head 裡，結案停下後要補的工作會從預設 branch 開新的 branch。不採用（無人值守時取的預設，等維護者確認）。

### 遠端先讀 tip 再刪，不用強制旗標

以 `git ls-remote origin refs/heads/<branch>` 讀 tip，等於 PR 的 head 才執行 `git push origin --delete`。帶 lease 的強制推送能把比對與刪除合成一步，但它屬於 `--force` 一類的旗標，〈權限〉列為先問人，所以不用。讀與刪之間沒有鎖，這段時間推到那條已合併 branch 的 commit 會跟著被刪；寫進規格當作已知限制。

### 本機以 update-ref 帶舊值刪除

squash merge 之後本機 branch 不是預設 branch 的祖先，`git branch -d` 會拒絕；`git branch -D` 不檢查 tip。`git update-ref -d refs/heads/<branch> <舊值>` 只在 tip 仍是那個 commit 時刪除，比對與刪除是同一步。它不會拒絕被別的 worktree 佔用的 branch，也不清 `branch.<name>` 的 config，所以子命令自己先查 `git worktree list --porcelain`，刪完再移除 config 區段。

clone 正在那條 branch 上時先 `git checkout <default>`；切不過去（例如有會被覆寫的本機改動）就保留本機 branch、留在原地。切過去之後以 `git merge --ff-only origin/<default>` 快轉；快轉失敗只記錄，不保留 branch。

### 保留的方式是 --keep-branch 與 merged_branch

`/idd-all --keep-branch` 讓一次 run 保留 branch；IDD config 的 `merged_branch`（`delete` 或 `keep`）管整個 repo。沒有設定時是 `delete`；讀不懂的值當成 `keep` 並印警告，打錯字時落在不刪的那一邊。旗標優先於 config。`close-stage.py init` 以必填值 `--merged-branch delete|keep` 把它寫進 run-state；沒有這個欄位的 run-state（舊版 `init` 寫的）讓 `delete-branch` 不動作。

這是無人值守時取的預設，等維護者確認。理由：刪除由程式執行，執行者自己的規則比 skill 嚴格時，需要一個不刪的方式，〈權限〉寫的「以他的規則為準」才做得到。

### 刪除失敗不改變 merge 的結果

`delete-branch` 只在結果檔加一個欄位 `branch_cleanup`，其他欄位（含 `status`）原樣保留。走到兩條 branch 的檢查就以 0 結束，即使有一條刪不掉。沒有可處理的對象時以 3 結束，印 `"status": "skipped"` 與原因。Phase 5c 不因為它的結束碼改變 `Done:` 裡 merge 與結案的那幾行。

### 只修改權限那一條 requirement，其餘寫成新增的一條

`idd-pr-hitl-modes` 的〈idd-all states which outward actions it runs without asking〉的表有一列把刪除 branch 歸在先問人，內容會變成不對，所以修改它。〈Clean verify leads to merge and close〉與〈Run report states what was done and how to undo it〉現有的每一句在加了刪除之後仍然成立（刪除是多出來的步驟、回報是多出來的行），所以不修改；新的行為全部寫在新增的 requirement〈The close stage deletes the run's merged branch〉。#644 的 Diagnosis 原本估計要改三條，這裡收窄成改一條、加一條。

## Implementation Contract

**行為**（執行者看到的）：

- PR path 的 `/idd-all` 合併並跑過 `/idd-close` 之後，遠端與本機不再有這次 run 的 branch，clone 在預設 branch 上，並已快轉到 `origin/<default>`。
- 帶 `--keep-branch`、或 config 設 `merged_branch: keep` 的 run 與現在相同：兩條 branch 都留著，clone 留在 run 的 branch 上。
- Phase 6 的 `Done:` 多一行寫遠端與本機各自的結果（刪了、本來就不在、保留與原因）；有刪除時 `Undo:` 多出還原的指令。

**介面**：

- `close-stage.py init` 新增必填 `--merged-branch delete|keep`。缺少或其他值：結束碼 64，不寫 run-state。
- `close-stage.py delete-branch --cwd <dir> --repo <owner/repo> --issue <N>`，印一行 JSON：
  - `{"status": "done", "branch": …, "sha": …, "pr": …, "remote": "deleted|absent|kept", "remote_reason": …, "local": "deleted|absent|kept", "local_reason": …, "now_on": …, "default_updated": true|false, "restore": [ … ]}`，結束碼 0。`remote_reason`、`local_reason` 只在對應的值是 `kept` 時出現。
  - `{"status": "kept", "reason": …}`，結束碼 0：run-state 的 `merged_branch` 是 `keep`。
  - `{"status": "skipped", "reason": …}`，結束碼 3：沒有結果檔、結果不是 `merged`、run-state 讀不到或不是這個 repo 與 issue、沒有 `merged_branch` 欄位、path 不是 `PR`、branch 名稱是預設 branch 或不是一般的 branch 名稱。
  - 參數錯誤：結束碼 64。
- 結果檔新增欄位 `branch_cleanup`，內容是上面 `done` 那一行去掉 `status`。
- `restore` 的指令：本機 branch 不在了時 `git fetch origin refs/pull/<P>/head:refs/heads/<branch>`；遠端被刪時再加 `git push origin refs/heads/<branch>:refs/heads/<branch>`。
- `/idd-all` 的 Step 0.2 印一行 `→ Merged branch: delete|keep — <來源>`，Step 0.7 把值傳給 `init`。
- config 欄位 `merged_branch`，說明寫在 `references/config-protocol.md`。

**失敗時**：PR 讀不到或不符合 → 兩條都保留並寫原因；遠端讀不到或刪除被拒 → 遠端保留；切不到預設 branch、tip 不同、被別的 worktree 佔用 → 本機保留。任何一種都不改 `status`，也不讓 `/idd-all` 的回報少掉 merge 與結案的行。

**驗收**：規格每個 Example 各有一個帶 `spec-example:` 標記的測試，在改程式之前先失敗；`bash plugins/issue-driven-dev/scripts/run-all-tests.sh` 全部通過；`spectra validate` 通過。

**範圍內**：`plugins/issue-driven-dev/scripts/close-stage.py`、`plugins/issue-driven-dev/skills/idd-all/SKILL.md`、`plugins/issue-driven-dev/references/config-protocol.md`、`plugins/issue-driven-dev/scripts/tests/` 底下 close-stage、skill-arg-parsing、merge-and-close-contract 三組測試、`plugins/issue-driven-dev/CHANGELOG.md` 與列出 `/idd-all` 旗標的文件。

**範圍外**：`run_pr` 與 `run_direct` 的合併與推送流程、`/idd-close`、`/idd-all-chain`、verify 與 CI 閘門。

## Risks / Trade-offs

- [切到預設 branch 時 git 覆寫被忽略、而預設 branch 有追蹤的檔（#587）] → 合併後兩邊的樹幾乎相同，機率低；checkout 失敗就保留本機 branch。#587 定案後照它的寫法改。
- [讀 tip 到刪除之間的空窗] → 寫成規格的已知限制；被刪的 commit 若已在 PR 的 head 之後才推上去，只留在推送者的本機。
- [還原依賴 `refs/pull/<N>/head`] → 規格寫成依賴而非保證；依據是三個 PR 在 branch 刪除十天後仍讀得到，GitHub 的文件沒有查證。
- [repo 的規則不准刪 branch] → 刪除失敗只回報。
- [已安裝的舊版 SKILL 配新版 `close-stage.py`] → `init` 缺 `--merged-branch` 會以 64 結束，SKILL 的 Step 0.7 照原本的規則繼續、close stage 因為沒有 run-state 停在 verified。plugin 的 SKILL 與 script 一起發布，正常安裝不會出現這種組合。

## Migration Plan

- 這是行為改變（**BREAKING**）：升級後 PR path 的 run 合併後會刪 branch、clone 停在預設 branch。`CHANGELOG.md` 的條目寫明，並寫出保留的兩種方式。
- 回復：帶 `--keep-branch` 或設 `merged_branch: keep` 就回到原本的行為；已刪的 branch 照回報的 `Undo:` 還原。
- 不需要資料遷移。舊的 run-state（沒有 `merged_branch`）只會讓 `delete-branch` 不動作。

## Open Questions

- 維護者是否同意提供 `--keep-branch` 與 `merged_branch`（#644 Diagnosis 的第一則 Choice Default Record）。
- 維護者是否同意已合併而結案停下時照刪（第二則 Choice Default Record）。
