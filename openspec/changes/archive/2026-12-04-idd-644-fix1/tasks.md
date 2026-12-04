## 1. 測試：先寫、先看它失敗

- [x] 1.1 Example「delete-branch by the pull request and the two tips」新增的十列：在 `plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh` 的同一個標記下，各建一個用真的 git 與本機 bare remote 的情境。被忽略的 `local.cfg`（預設 branch 還追蹤它）在 `delete-branch` 之後內容不變、本機 branch 保留、clone 留在 `idd/7-x`；`origin` 的預設 branch 追蹤 `gen/out.txt` 而工作樹有被忽略的同名檔時，內容不變、`default_updated` 是 false；symbolic ref 那一列檢查 `keep` 還在；PR 10（head）、PR 11（base）、列不出 open PR 三列檢查遠端 branch 還在、原因寫出 PR 號碼；fork 來的同名 PR 那一列兩條都刪；`origin` 是另一個 repo 時兩條都保留、git 沒有被要求 fetch；`origin` 帶帳密時原因裡沒有 `SECRET`；`CLOSED` 那一列兩條都保留。驗證：改 `close-stage.py` 之前跑 `bash plugins/issue-driven-dev/scripts/tests/close-stage/test.sh`，除了 `CLOSED` 那一列，新的列都失敗。
- [x] 1.2 Example「delete-branch with nothing to act on」：新增「run-state 的預設 branch 是 `--x`」一列；每一列加上 clone 仍在 `idd/7-x`、git 沒有被要求 checkout 的檢查。驗證：同一組測試，這些檢查在目前的程式上通過（補的是測試沒有鎖住的行為）。
- [x] 1.3 Example「keep or delete by flag and config」新增的兩列：在 `plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh` 的同一個標記下，空檔、只有空白、兩個 JSON 物件、不是 JSON 的設定檔都得到 `keep` 與警告；`--keep-branches`、`--keep-branch=yes`、`--keep` 讓區塊停下，訊息裡有 `--keep-branch`。驗證：改 SKILL 之前這些檢查失敗（不是 JSON 那一種原本就通過）。
- [x] 1.4 Example「restoring the remote branch after the local branch moved」：`scenarios.sh` 加帶標記 `spec-example: idd-pr-hitl-modes / restoring the remote branch after the local branch moved` 的情境，在本機 tip 多一個 commit 的情況下實際執行 `branch_cleanup.restore`，檢查指令只有一句、遠端 `idd/7-x` 回到 head commit、本機 branch 仍在後來的 commit。Example「restoring a deleted branch」的檢查改成新的 push 指令。驗證：改程式之前，還原後遠端指向本機後來的 commit，檢查失敗。
- [x] 1.5 Example「a second delete-branch call」新增的一列：第一次呼叫時本機沒有那條 branch（記 `absent`），之後建立同名 branch，第二次呼叫把它刪掉並記 `deleted`。驗證：檢查在目前的程式上通過，而把 `absent` 也當成已刪的破壞版會讓它失敗。
- [x] 1.6 Example「the result record changes while the branches are handled」：`scenarios.sh` 加帶標記的情境，用記錄 git 呼叫的包裝，在本機 branch 被刪之後把結果檔換成 `stopped` 的紀錄；檢查結束碼 0、印出的那一行有 `done`、兩個 `deleted`、兩句 `restore` 與 `result_file`，結果檔沒有 `branch_cleanup`。驗證：檢查在目前的程式上通過（補的是規格新寫的句子）。
- [x] 1.7 Example「Phase 5c.4 calls delete-branch only for a merged result」：在 `plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh` 加帶標記的檢查，把 SKILL 裡 `# >>> delete-branch` 與 `# <<< delete-branch` 之間的區塊抽出來，在 bash 與 zsh 下配一個只記錄呼叫的 `close-stage.py` 執行，逐列比對表裡七種情況。驗證：SKILL 還沒有這兩行標記時檢查失敗。
- [x] 1.8 requirement「idd-all states which outward actions it runs without asking」的 Example「which actions idd-all runs and reports, and which it asks about」：同一個檔的標記下，表裡十一列各檢查 SKILL〈權限〉對應的那一列（動作、落在哪張表、Undo 或理由）。驗證：刪除那兩列的新文字在改 SKILL 之前失敗，其餘九列通過。
- [x] 1.9 Example「Phase 5c runs delete-branch after the close attempt」：補上「結果是 `merged` 時才做」那一句的檢查；`--merged-branch` 的檢查只看 Step 0.7 那一段；Phase 6 的文字要有 `result_file`、用法錯誤、讀不到結果檔，以及結案停下時 `Next:` 的那一句。驗證：Phase 6 的新文字在改 SKILL 之前失敗。
- [x] 1.10 `land_squash` 之後確認遠端的預設 branch 真的前進了，快轉的檢查才有意義。驗證：`db-both` 多一個通過的檢查；把 `land_squash` 改成什麼都不做時那個檢查失敗。

## 2. close-stage.py

- [x] 2.1 [after: 1.1, 1.4] `delete-branch` 的本機與還原行為照 requirement「The close stage deletes the run's merged branch」修改後的條文：checkout 與快轉帶 `--no-overwrite-ignore`；symbolic ref 保留，刪除帶 `--no-deref`；`origin` 不是這個 repo 時兩條都保留、不 fetch，訊息去掉帳密；`restore` 的 push 寫 commit。驗證：task 1.1（除了 PR 那四列）與 1.4 的檢查通過，`close-stage` 測試其餘的檢查仍然通過。
- [x] 2.2 [after: 2.1] 遠端 tip 相符時先列出以這條 branch 為 head 或 base 的 open PR（fork 的不算），有任何一個或列不出來就保留遠端並寫出 PR 號碼；`fake-gh.py` 依查詢的欄位回答，預設是沒有。驗證：task 1.1 的 PR 四列通過，既有情境的遠端結果不變。

## 3. idd-all 的 SKILL 與文件

- [x] 3.1 [after: 1.3] `skills/idd-all/SKILL.md` Step 0.2 的區塊把設定檔讀成「剛好一個 JSON 物件」，不是就保留並警告；參數迴圈對以 `--keep` 開頭、不是 `--keep-branch` 的旗標停下。驗證：task 1.3 的檢查在 bash 與 zsh 下通過。
- [x] 3.2 [after: 1.7, 1.8, 1.9, 2.2] SKILL 的 5c.4 加上兩行標記並改寫說明（不覆寫沒有被追蹤的檔、其他 open PR、`origin`、symbolic ref；拿掉已經不成立的已知限制）；Phase 6 寫明結果檔沒有紀錄、用法錯誤、讀不到結果檔時印什麼，以及結案停下時的 `Next:`；〈權限〉兩張表的刪除兩列與「abort 時」清單改成與行為一致。驗證：task 1.7、1.8、1.9 的檢查通過。
- [x] 3.3 [after: 2.1] `references/config-protocol.md`（還原指令、不是一個 JSON 物件的設定檔）、`plugins/issue-driven-dev/CHANGELOG.md`（逐條保留、checkout 或快轉可能失敗、改動之前的行為）與 `docs/commands.md` 的句子改成與行為一致。驗證：`grep -n 'Nothing is deleted\|listed them' plugins/issue-driven-dev/CHANGELOG.md` 沒有結果，`grep -rn 'refs/heads/<branch>:refs/heads/<branch>' plugins docs` 只剩 `merge-and-close-contract/test.sh` 裡否定它的那一行。

## 4. 整體驗證

- [x] 4.1 [after: 2.2, 3.2, 3.3] （第 5 節做完之後才跑）`bash plugins/issue-driven-dev/scripts/run-all-tests.sh` 全部通過；破壞版檢查（原有的 32 個、第 1 輪存活的兩個、這一輪新增判斷各一個）每一個都讓 `close-stage` 測試失敗；`spectra validate idd-644-fix1` 通過。驗證：三個指令的結束碼都是 0。

## 5. spectra-verify 之後的補充

- [x] 5.1 規格新寫、還沒有測試的三個行為補上檢查：`now_on` 是 `HEAD`（clone 不在任何 branch 上）、`now_on` 是 `unknown`（刪除之後 git 說不出 clone 在哪條 branch）、刪除之前發生沒預期的例外時回 `skipped` 與結束碼 3、原因寫出錯誤的名稱。Example「delete-branch by the pull request and the two tips」加兩列，「delete-branch with nothing to act on」加一列。驗證：`bash plugins/issue-driven-dev/scripts/tests/close-stage/test.sh` 裡這三項通過（補的是已有的行為），把 `now_on` 的兩個值各改掉的破壞版會讓它們失敗。
- [x] 5.2 `origin` 的訊息去帳密只刪到第一個 `@`，密碼本身含 `@` 時留下後半段：同一個 Example 的帳密那一列加 `https://user:p@SECRET@example.test/o/r.git`，先看它失敗，再把 `no_userinfo` 改成刪到路徑之前的最後一個 `@`。驗證：新的檢查先失敗、改完通過。
- [x] 5.3 規格的 `Next:` 那一句加上「`delete-branch` 刪掉了本機 branch」的條件，與 SKILL 一致；SKILL Phase 6 讀印出那一行的條件拿掉「結果檔裡沒有 `branch_cleanup`」，與規格一致。驗證：`merge-and-close-contract` 測試通過，`spectra validate idd-644-fix1` 通過。
