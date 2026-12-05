## Why

`/idd-all` 的 close stage 合併 PR 之後不動這次 run 的 branch，〈權限〉又把刪除 branch 列為先問人，所以每次 run 結束都留下遠端與本機各一條已合併的 branch，報告把它們列出來等人回答（#644）。維護者在 2026-12-04 決定：合併之後由 `/idd-all` 預設直接刪掉這兩條 branch，做完回報。權限表原本的理由「刪掉的 commit 找不回來」對已合併、tip 等於 PR head 的 branch 不成立：commit 仍在 `refs/pull/<N>/head`。

## What Changes

- `scripts/close-stage.py` 新增子命令 `delete-branch`。結果檔的 `status` 是 `merged`、run-state 記錄 `delete` 時，它在同一個 process 裡重新確認 PR（`MERGED`、head branch 是 run-state 的 branch、head commit 是驗證過的 commit、不是 fork 的 PR），然後刪除這次 run 的 branch：
  - 遠端：branch 已不存在就記為 `absent`；tip 等於 PR 的 head 才 `git push origin --delete`；其他情況不刪並記原因。不帶任何 `--force` 旗標。
  - 本機：branch 不存在記為 `absent`；被別的 worktree 佔用、或 tip 不等於 PR 的 head 時不刪；clone 正在那條 branch 上時，先切到預設 branch 並快轉到 `origin/<default>`，切不過去就不刪；以 `git update-ref -d` 帶舊值刪除，並移除該 branch 的 config 區段。
  - 每個結果寫進結果檔的新欄位 `branch_cleanup`，並印成一行 JSON。子命令有執行就以 0 結束（刪除失敗也是）；結果檔的 `status` 不變。沒有可處理的對象（沒有結果檔、結果不是 `merged`、run-state 讀不到）時以 3 結束並說明原因。
- `close-stage.py init` 多一個必填值 `--merged-branch delete|keep`，寫進 run-state。
- `/idd-all` 多一個旗標 `--keep-branch`；IDD config 多一個欄位 `merged_branch`（`delete` 或 `keep`；沒有設定時是 `delete`；其他值當成 `keep` 並印警告）。旗標優先於 config。
- `skills/idd-all/SKILL.md`：Step 0.2 解析旗標與 config、Step 0.7 把值傳給 `init`；Phase 5c 加一步，結果是 `merged` 時在 `/idd-close` 跑過之後呼叫 `delete-branch`（不論結案有沒有完成）；Phase 6 的 `Done:` 與 `Undo:` 加上刪除與還原的行；〈權限〉兩張表、Failure Modes、鐵律與範例跟著改。
- **BREAKING**：PR path 的 `/idd-all` 在合併之後不再留下這次 run 的 branch，clone 會停在更新過的預設 branch，不再停在 run 的 branch。要保留的 run 帶 `--keep-branch`，或在 config 設 `merged_branch: keep`。
- `references/config-protocol.md` 新增 `merged_branch` 欄位的說明；`CHANGELOG.md` 與其他描述合併後行為的文件跟著改。

## Non-Goals (optional)

- 不用 `gh pr merge --delete-branch`：刪除會綁進合併的指令，兩者之間做不了 tip 的檢查，刪除失敗也會混進合併的結束碼。
- 不在 `run_pr` 裡刪：那會在 `/idd-close` 之前切換 clone 的 branch，改變它讀到的 HEAD。
- 不用帶 lease 的強制推送刪遠端 branch：〈權限〉把任何 `--force` 列為先問人。讀 tip 與刪除之間的空窗寫成已知限制。
- 不處理 `--review`、`--in-chain`、direct-commit 與 meeting 的 run（它們不經 close stage 合併 PR），也不處理 `/idd-all-chain` 的 cluster branch。
- 不清理遠端既有的已合併 branch（#649）。
- 其他的刪除（PR 還開著或沒合併就關掉、tip 不同、不是這次 run 的 branch）照舊先問人。

ASSUMPTION: 維護者對「預設直接刪，還是做成預設關閉的設定」的回答是「對」，這裡讀成前者（預設直接刪）。這個讀法記在 #644 的 Decision 留言。

ASSUMPTION: 提供 `--keep-branch` 與 `merged_branch` 是無人值守時取的預設（#644 Diagnosis 的 Choice Default Record），維護者還沒有確認。理由：刪除由程式執行，執行者自己的規則比 skill 嚴格時，需要一個不刪的方式。

ASSUMPTION: 已合併而 `/idd-close` 停下沒有結案時照刪，同樣是無人值守時取的預設（#644 Diagnosis 的 Choice Default Record）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: close stage 合併之後刪除這次 run 的 branch（新增一條 requirement，含保留的方式、結果的紀錄與 run report 多出的行）；「刪除 branch」在權限表裡拆成已合併的（做完回報）與其他的（先問人）。

## Impact

- Affected specs: `idd-pr-hitl-modes`（新增一條 requirement，修改權限表那一條；合併與結案、run report 兩條的現有句子仍然成立，不修改，理由見 design.md）
- Affected code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - 其他描述合併後行為或列出 `/idd-all` 旗標的文件與測試，以 apply 時的搜尋結果為準
- 使用者：PR path 的 `/idd-all` 合併後不再留下 branch；回報多出刪除與還原的行。
