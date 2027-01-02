## 1. 測試

- [x] 1.1 Example「what is asked of each issue of a group」的新列：`issue-group` 用假的查詢答案，也用真的 `check-existing-work.sh` 跑（從 fork 來的 PR、Current Status 指名的 PR、`unknown` 而有自己的 branch）；驗證：在 5661cbef 上失敗 15 項
- [x] 1.2 Example「what each step is given」的新列：`merge-and-close-contract` 執行 Phase 3a 的區塊，並查另外三處文字；驗證：在 5661cbef 上失敗 4 項
- [x] 1.3 Example「what the close stage answers for a group」的新列，以及原有兩列少掉的斷言（`init` 只指名 #7、PASS 報告上的 `gate`）：`close-stage`；驗證：新列在 5661cbef 上失敗，補上的斷言在那裡就通過
- [x] 1.4 Example「what is read for each issue of a review」的新列：`verify-external-writes` 執行 Step 0.7 的區塊，`spec-wrapper-contract` 執行規格對照的區塊；驗證：在 5661cbef 上失敗
- [x] 1.5 Example「what the requirements reviewer is asked for」的新列：`verify-round`；驗證：在 5661cbef 上 `rules` 不認得 `--exempt-issues`

## 2. 程式與 skill

- [x] 2.1 [after: 1.1] `check-existing-work.sh` 的 `fork`；`issue-group.py` 的 `is_work` 與 `ours`
- [x] 2.2 [after: 1.2] `idd-all` Phase 3a 與 Phase 4 的 commit 寫法；Step 0.7 停下時只說 branch 留著
- [x] 2.3 [after: 1.3] `close-stage.py` 的 `section_coverage`、`run_identity` 與 `left_out_reason`
- [x] 2.4 [after: 1.4, 1.5] `idd-verify` Step 0.7 與規格對照的區塊；`verify-round.py rules --exempt-issues`

## 3. 規格與文件

- [x] 3.1 「The close stage merges a group only when every issue allows it」寫窄到會合併 PR 的 run，並寫明 rest run 的例外
- [x] 3.2 `north-star-tracker` 與 `cloud-session-runtime` 各改一句，與現在的行為一致
- [x] 3.3 `references/issue-group.md`：commit 的寫法、push 之後怎麼拿掉一張、還沒開 PR 就停下的一組；`rules/commit-issue-reference.md` 與 `CHANGELOG.md`
