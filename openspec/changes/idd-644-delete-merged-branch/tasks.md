## 1. 測試：先寫、先看它失敗

- [x] 1.1 requirement「The close stage deletes the run's merged branch」的 Example「init records whether the run keeps its branch」：在 `plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh` 加一段帶標記 `spec-example: idd-pr-hitl-modes / init records whether the run keeps its branch` 的 scenario，逐列檢查表裡四種 `init` 呼叫的結束碼與 run-state 的 `merged_branch`。驗證：改 `close-stage.py` 之前跑 `bash plugins/issue-driven-dev/scripts/tests/close-stage/test.sh`，這一段失敗、其餘通過。
- [x] 1.2 Example「delete-branch by the pull request and the two tips」：同一個檔加帶標記 `spec-example: idd-pr-hitl-modes / delete-branch by the pull request and the two tips` 的 scenario，表裡十六列各建一個用真的 git 與本機 bare remote 的情境（`fake-gh.py` 回答 PR 的狀態），檢查印出的 `remote`、`local`、結束碼 0、branch 實際在不在、clone 所在的 branch，以及結果檔的 `status` 仍是 `merged`（設計決定「刪除失敗不改變 merge 的結果」）。驗證：實作前這一段失敗（沒有 `delete-branch` 子命令）。
- [x] 1.3 Example「delete-branch with nothing to act on」：同一個檔加帶標記 `spec-example: idd-pr-hitl-modes / delete-branch with nothing to act on` 的 scenario，表裡九列各檢查印出的 `status`、結束碼、沒有任何 branch 被刪、也沒有 `git push`。驗證：實作前失敗。
- [x] 1.4 Example「restoring a deleted branch」：同一個檔加帶標記 `spec-example: idd-pr-hitl-modes / restoring a deleted branch` 的 scenario：在 bare remote 建 `refs/pull/9/head`，跑 `delete-branch`，再依序執行結果檔 `branch_cleanup.restore` 的每一個指令，檢查本機與遠端的 `idd/7-x` 都回到 head commit。驗證：實作前失敗。
- [x] 1.5 Example「keep or delete by flag and config」：在 `plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh` 加帶標記 `spec-example: idd-pr-hitl-modes / keep or delete by flag and config` 的檢查，在 bash 與 zsh 下執行 `skills/idd-all/SKILL.md` Step 0.2 的區塊，逐列比對表裡七種旗標與 config 的組合得到的值與警告。驗證：改 SKILL 之前跑 `bash plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh`，新的檢查失敗。
- [x] 1.6 Example「Phase 5c runs delete-branch after the close attempt」：在 `plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh` 加帶標記 `spec-example: idd-pr-hitl-modes / Phase 5c runs delete-branch after the close attempt` 的檢查：`delete-branch` 的區塊在 `confirm-close` 的區塊之後、文字寫明結果是 `merged` 時不論結案有沒有完成都執行、Step 0.7 把 `--merged-branch` 傳給 `init`、Phase 6 的回報樣板有 branch 的 `Done:` 行與 `Undo:` 行。驗證：改 SKILL 之前這幾項失敗。
- [x] 1.7 requirement「idd-all states which outward actions it runs without asking」的 Example「which actions idd-all runs and reports, and which it asks about」：在 `plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh` 加帶標記 `spec-example: idd-pr-hitl-modes / which actions idd-all runs and reports, and which it asks about` 的檢查：SKILL〈權限〉的「做完回報」表有「刪除這次 run 已合併的 branch」那一列與還原指令，「先問人」表的刪除那一列只講其他的 branch。驗證：改 SKILL 之前失敗。

## 2. close-stage.py

- [x] 2.1 [after: 1.1] `init` 新增必填的 `--merged-branch delete|keep`，寫進 run-state 的 `merged_branch`；缺少或其他值時結束碼 64、不寫 run-state（設計決定「保留的方式是 --keep-branch 與 merged_branch」）。測試裡每一個呼叫 `init` 的地方（`scripts/tests/close-stage/scenarios.sh`、`scripts/tests/stop-mode-log/test.sh`）都補上這個值。驗證：task 1.1 的 scenario 通過，這兩組測試其餘的檢查仍然通過。
- [x] 2.2 [after: 2.1, 1.2, 1.3, 1.4] 新增子命令 `delete-branch`，行為照 requirement「The close stage deletes the run's merged branch」：先讀結果檔與 run-state，再重新讀 PR，然後處理遠端（設計決定「遠端先讀 tip 再刪，不用強制旗標」）與本機（設計決定「本機以 update-ref 帶舊值刪除」），把結果寫進結果檔的 `branch_cleanup` 並印一行 JSON；`fake-gh.py` 補上它需要的 PR 讀取。檔頭的說明與 `main` 的用法訊息列出新的子命令。驗證：task 1.2、1.3、1.4 的 scenario 通過，`bash plugins/issue-driven-dev/scripts/tests/close-stage/test.sh` 全部通過。

## 3. idd-all 的 SKILL 與文件

- [x] 3.1 [after: 1.5, 2.1] `skills/idd-all/SKILL.md` 的 Step 0.2 解析 `--keep-branch` 與 config 的 `merged_branch`，印 `→ Merged branch: <值> — <來源>`；Step 0.7 把值以 `--merged-branch` 傳給 `init`；Step 0.1 的參數表與 Step 0 的 task 說明提到新旗標。驗證：task 1.5 的檢查在 bash 與 zsh 下通過。
- [x] 3.2 [after: 1.6, 2.2, 3.1] Phase 5c 新增一步：結果是 `merged` 時，在 `/idd-close` 與 `confirm-close` 之後呼叫 `close-stage.py delete-branch`，不論結案有沒有完成（設計決定「刪除由子命令 delete-branch 做，排在結案步驟之後」）；Phase 6 的 `Done:` 加上 branch 的結果行、`Undo:` 加上還原的指令，欄位取自結果檔的 `branch_cleanup`；Failure Modes、鐵律與範例跟著改，Phase 5c 的 merge 那一列不再寫「不刪 branch」。驗證：task 1.6 的檢查通過，`bash plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh` 全部通過。
- [x] 3.3 [after: 1.7, 3.2] 〈權限〉的「做完回報」表新增「刪除這次 run 已合併的 branch」一列（條件與還原指令），「先問人」表的刪除那一列改成只適用於其他的 branch，理由欄跟著改（requirement「idd-all states which outward actions it runs without asking」；設計決定「只修改權限那一條 requirement，其餘寫成新增的一條」說明規格為什麼只改這一條）。驗證：task 1.7 的檢查通過。
- [x] 3.4 [after: 3.1] `references/config-protocol.md` 新增 `merged_branch` 欄位的一節（兩個值、沒有設定時的值、讀不懂的值怎麼處理、與 `--keep-branch` 的優先順序）；`plugins/issue-driven-dev/CHANGELOG.md` 加一則標 BREAKING 的條目，寫明合併後會刪 branch 與兩種保留的方式；`plugins/issue-driven-dev/README.md` 與 `plugins/issue-driven-dev/CLAUDE.md` 裡列出 `/idd-all` 旗標或描述合併後行為的段落跟著改。驗證：以 `grep -rn -- '--keep-branch\|merged_branch' plugins/issue-driven-dev docs README.md` 確認每一處說法一致，文件檢查類的測試（`docs-catalog-sync`、`path-map-sync`、`skill-description-contract`）通過。

## 4. 整體驗證

- [ ] 4.1 [after: 2.2, 3.2, 3.3, 3.4] `bash plugins/issue-driven-dev/scripts/run-all-tests.sh` 全部通過，`spectra validate idd-644-delete-merged-branch` 通過。驗證：兩個指令的結束碼都是 0，測試摘要沒有失敗的項目。
