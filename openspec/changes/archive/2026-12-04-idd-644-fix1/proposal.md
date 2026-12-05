## Problem

#644 的 verify 第 1 輪（6 席審查）在 `close-stage.py delete-branch` 與 `/idd-all` 的相關段落找到三個要先修的問題，以及一批小的缺口：

- 切到預設 branch 與快轉用的是一般的 `git checkout` 與 `git merge --ff-only`，兩個都會無聲覆寫被忽略、沒有被追蹤的本機檔。PR 把某個檔改成不追蹤時，本機那一份會被蓋掉再刪掉。
- 遠端刪掉、本機因為 tip 不同而保留時，`restore` 推的是本機的 branch，照著做會把沒推過的 commit 推上遠端。
- 刪遠端 branch 之前沒有查其他用到它的 open PR：以它為 head 的 PR 會被 GitHub 關掉，以它為 base 的會被改指，還原 branch 也復原不了。
- 其餘：設定檔是空檔時落到預設刪除；symbolic ref 會刪到它指向的 branch；`origin` 不符時本機那一邊仍會 fetch；幾個錯誤路徑的輸出規格沒有寫；兩個帶標記的測試沒有完整檢查它的 Example；文件有幾句與行為不符；打錯的 `--keep-branch` 會被忽略。

## Root Cause

第一版把「離開 run 的 branch」當成普通的切換，沒有把工作樹上不受 git 管的檔案算進「不能弄丟的東西」；`restore` 以 branch 名稱為單位，沒有以紀錄裡的 commit 為單位；「做完回報」的條件只看這一條 branch 與它的 PR，沒有看別人的 PR。

## Proposed Solution

- checkout 與快轉都加 `--no-overwrite-ignore`；會覆寫沒有被追蹤的檔時停下，本機 branch 保留（checkout）或只記錄快轉沒有成功。
- `restore` 的 push 改成 `git push origin <head commit>:refs/heads/<branch>`。
- 遠端 tip 相符時，先列出以這條 branch 為 head 或 base 的 open PR（fork 來的同名 branch 不算）；有任何一個、或列不出來，就保留遠端。
- 本機 branch 是 symbolic ref 時保留，刪除加 `--no-deref`。
- `origin` 不是這個 repo 時兩條都保留、不 fetch，訊息不帶 URL 裡的帳密。
- 設定檔不是剛好一個 JSON 物件時保留 branch；以 `--keep` 開頭但不是 `--keep-branch` 的旗標讓 `/idd-all` 停下。
- 規格補上原本沒寫的行為（`result_file`、沒預期的例外、`now_on` 的值、預設 branch 名稱不合法）；Phase 6 寫明結果檔沒有紀錄時從哪裡取資料。
- 測試：每一項先寫出在目前程式上會失敗的檢查；補上 CLOSED、第二次呼叫的 `absent`、不動作時 clone 不換 branch；5c.4 的區塊抽出來實際執行。

ASSUMPTION: 以這條 branch 為 base 的 open PR 也算「有別的 PR 用到」，一樣保留遠端。GitHub 會把那種 PR 改指到合併的目標，這是它自己自動刪 branch 時也會做的事，但那仍然是改到別人的 PR，所以取保守的一邊。

## Non-Goals (optional)

- 刪除之前先寫下紀錄、讓中斷後的重跑接得上（第 1 輪第 5 項的另一半）：要新增一種中間狀態，不在這一輪。
- 結果檔帶 `run_id` 並由 `delete-branch` 比對（第 12 項）：要改 `run` 寫結果檔的地方，不在這一輪。
- 用 lease 關掉讀取到刪除之間的空窗（第 18 項）：牽涉「任何 `--force` 都先問」的規則，等維護者決定。
- 結案停下時要不要照刪：仍是 Diagnosis 的 Choice Default Record，這一輪只在 `Next:` 多寫一句。

## Success Criteria

- 兩個新情境裡，被忽略的本機檔在 `delete-branch` 之後內容不變。
- 本機 tip 不同的情境實際執行 `restore` 之後，遠端 branch 在 PR 的 head，本機 branch 沒動。
- 有另一個 open PR 以這條 branch 為 head 或 base 時，遠端 branch 還在，原因寫出那個 PR 的號碼。
- `bash plugins/issue-driven-dev/scripts/run-all-tests.sh` 全部通過；破壞版檢查（含第 1 輪存活的兩個）每一個都讓測試失敗。

## Impact

- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - Modified: plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh
  - Modified: plugins/issue-driven-dev/references/config-protocol.md
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
  - Modified: docs/commands.md
  - Modified: openspec/specs/idd-pr-hitl-modes/spec.md
