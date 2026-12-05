## 1. 測試：先寫、先看它失敗

- [x] 1.1 requirement「The close stage deletes the run's merged branch」的 Example「delete-branch by the pull request and the two tips」新增的列（push 刪掉之後以非零結束、push 失敗之後讀不到遠端、查 PR 時被推上新 commit、SCP 形式的 `origin`、本機預設 branch 領先、`post-checkout` hook 以 1 結束、檢查之後變成 symbolic ref、fork 開的以它為 base 的 PR、head 找到 PR 而 base 列不出來、清單到上限）：在 `plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh` 同一個標記下各建一個情境；`plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py` 核對 `--head`、`--base` 後面的 branch，另有 base 查詢自己的結束碼與 PR 查詢時執行一次的 hook；git 的包裝加 push 與 update-ref 前後的 hook。驗證：push 失敗的兩列、查 PR 時被推上 commit、SCP、fork 的 base、head 找到而 base 失敗、清單到上限，在目前的程式上失敗；其餘幾列記錄現有的行為，由 4.2 的破壞版確認。
- [x] 1.2 同一條 requirement 的 Example「delete-branch with nothing to act on」新增的五列（`merged_branch` 是 `later`、結果檔沒有 `run_id`、`run_id` 不同、預設 branch 是 `main.lock`、run 的 branch 是 `idd/7-x.lock`），另在「both at the head」那一列確認合併的結果檔帶 run-state 的 `run_id`。驗證：五列與 `run_id` 的檢查在目前的程式上失敗（`later` 那一列失敗在原因的字）。另補一個不帶標記的檢查：遠端沒有那條 branch 時不查 open PR。
- [x] 1.3 同一條 requirement 的 Example「a second delete-branch call」新增的兩列（`deleting` 而那一邊已經不在、`deleting` 而本機 branch 還在），以及刪除之前結果檔記著 `deleting`：用 git 包裝的 hook 在 push 與 update-ref 執行的那一刻讀結果檔；結果檔在查 PR 時被換掉（換成 `stopped`、或換成別次 run 的 `merged` 紀錄），兩邊都保留；`deleting` 而 PR 讀不到時遠端記 `unknown`。驗證：遠端 `deleting` 的兩列、刪除前的紀錄與換掉紀錄的情況在目前的程式上失敗；本機 `deleting` 那一列記錄現有的行為，由 4.2 的破壞版確認。
- [x] 1.4 同一條 requirement 的 Example「the result record changes while the branches are handled」新增的一句：結果檔在處理期間被換成巢狀十萬層的 JSON，印出的那一行有 `result_file`、以 0 結束、沒有 traceback。驗證：在目前的程式上失敗。
- [x] 1.5 同一條 requirement 的 Example「keep or delete by flag and config」最後一列：`plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh` 對 idd-all 的區塊不預先定義 `abort`，`--keep-branches` 等三種以 64 結束、訊息有 `--keep-branch`、`KEEP_BRANCH` 沒有被設定。驗證：在目前的 SKILL 上失敗。
- [x] 1.6 同一條 requirement 的 Example「Phase 5c.4 calls delete-branch only for a merged result」新增的兩列（空檔、`merged` 之後接著不是 JSON 的文字）：在 `plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh` 的同一個標記下，bash 與 zsh 各跑一次。驗證：在目前的 SKILL 上失敗。
- [x] 1.7 requirement「idd-all states which outward actions it runs without asking」的 Example「which actions idd-all runs and reports, and which it asks about」：刪除那一列另外檢查兩個條件（PR 是 `MERGED`、tip 等於 PR 的 head）與「遠端那一條另外要沒有別的 open PR」；Phase 6 的 `Next:` 照 `now_on` 與 `default_updated` 寫的那幾句整句檢查；5c.4 不再寫「所以刪除之後 clone 在預設 branch 上」；整份 SKILL 沒有推本機 ref 的還原寫法。驗證：`Next:` 與 5c.4 的檢查在目前的 SKILL 上失敗。
- [x] 1.8 `run` 那一側：`scenarios.sh` 的 `run` 情境在 `origin` 帶帳密與 SCP 形式的帳號時，停下的原因不帶它們。驗證：SCP 那一種在目前的程式上失敗，帶密碼的那一種通過（記錄規格新寫的句子）。

## 2. 程式

- [x] 2.1 [after: 1.1, 1.8] requirement「The close stage deletes the run's merged branch」的遠端那一段：`plugins/issue-driven-dev/scripts/close-stage.py` 的 `delete_remote_branch` 先看 branch 在不在、再查 open PR（head 找到就不查 base，筆數到上限就保留）、再讀 tip、再刪；push 以非零結束時再讀遠端，記 `kept`、`deleted` 或 `unknown`；`no_userinfo` 也處理 SCP 形式。驗證：1.1 與 1.8 通過。
- [x] 2.2 [after: 1.2] 同一條 requirement 的跳過條件：`cmd_run` 寫的結果檔帶 `run_id`；`cmd_delete_branch` 比對 `run_id`、`merged_branch` 不合法時原因寫出那個值、兩個 branch 名稱另外以 `git check-ref-format --branch` 檢查。驗證：1.2 通過。
- [x] 2.3 [after: 1.3, 1.4, 2.1] 同一條 requirement 的紀錄：刪除每一邊之前寫 `deleting`（連同還原指令，檢查與最後一次寫入相同），寫不進去就保留；看到前一次的 `deleting` 而那一邊不在時記 `deleted`；`restore` 把 `unknown` 當成可能已刪；重讀結果檔時任何例外都當成寫不回。驗證：1.3、1.4 通過，既有的第二次呼叫與結果檔被換掉的情境照過。

## 3. 文字

- [x] 3.1 [after: 1.5, 1.6, 1.7] 同一條 requirement 與「idd-all states which outward actions it runs without asking」寫的 SKILL 行為：`plugins/issue-driven-dev/skills/idd-all/SKILL.md` 的 `# >>> arg-parse` 區塊開頭定義 `abort`（以 64 結束）；5c.4 以 `jq -s` 讀結果檔、遠端那一段照新的順序、`unknown`、`deleting`、checkout 以非零結束時照 `now_on`；Phase 6 的 branch 那一行與 `Next:` 照 `now_on` 與 `default_updated`；最後的範例推 commit；寫明還原指令在原本的 clone 執行。驗證：1.5 到 1.7 通過。
- [x] 3.2 [after: 3.1] 同一條 requirement 的文件：`plugins/issue-driven-dev/references/config-protocol.md`（`"delete"` 那一列照 `now_on`、不合法的設定檔印的是固定說明、只讀往上找到的第一個設定檔）、`plugins/issue-driven-dev/CLAUDE.md` 的 idd-all 那一列（遠端那一條另外要沒有別的 open PR）、`plugins/issue-driven-dev/CHANGELOG.md`。驗證：`bash plugins/issue-driven-dev/scripts/run-all-tests.sh` 裡的文字檢查通過。
- [x] 3.3 另開一張 issue：SKILL 其他 fence 裡沒有定義的 `abort`（早於 #644）。結果：#656。

## 4. 收尾

- [x] 4.1 [after: 2.3, 3.2] `bash plugins/issue-driven-dev/scripts/run-all-tests.sh` 全部通過，`spectra validate idd-644-fix2` 通過。結果：78 個測試套件、0 個失敗；`spectra validate idd-644-fix2` 通過，`spectra analyze` 沒有發現。之後補了 1.2、1.3 各一個不帶標記的檢查，close-stage 那一組重跑：272 個情境、1,770 個檢查、0 個失敗。
- [x] 4.2 [after: 4.1] 針對這一輪每個新行為各做一個破壞版，對應的測試失敗。結果：24 個破壞版，都改在複本上，只跑相關的情境或測試組：push 失敗後不再讀遠端；push 失敗後讀不到遠端記成 `kept`；`restore` 不把 `unknown` 算進去；比對的是查 PR 之前讀的 tip；遠端不存在時先查 PR；head 找到 PR 之後仍查 base；清單到上限仍採用；fork 也從 base 那份排除；查的是另一個 branch 名稱；SCP 形式留下帳號；`run` 不寫 `run_id`；`delete-branch` 不比對 `run_id`；`merged_branch` 不合法時不寫出那個值；不以 `git check-ref-format` 檢查名稱；遠端刪除前不留紀錄；本機刪除前不留紀錄；紀錄寫不進去仍刪遠端；刪除前的紀錄不比對 run；`deleting` 不收成 `deleted`；檢查沒過時 `deleting` 不記 `unknown`；最後一次寫入只接部分例外；`update-ref` 不帶 `--no-deref`；arg-parse 區塊不定義 `abort`；5c.4 不用 `jq -s`。第一次跑之前另補了兩個檢查（遠端不存在時不查 PR、刪除前的紀錄遇到別次 run 的結果檔），對應的兩個破壞版因此被抓到；24 個都沒有存活。
- [x] 4.3 [after: 4.2] `spectra-verify` 的三個 Warning 與兩個建議：前一次記為 `unknown` 的遠端已經不在時記 `deleted`；記為 `deleting` 或 `unknown` 而這次讀不到遠端時記 `unknown`（`close-stage.py` 的 `delete_remote_branch` 與 `cmd_delete_branch`，規格與 `scenarios.sh` 各兩列）；Phase 6 的 `deletion not confirmed` 加文字檢查；`Next:` 的備用指令指名 `origin` 並寫明分岔時要先由人處理；規格裡本機預設 branch 分岔的那一列寫清楚是分岔。第三個建議（「只讀往上找到的第一個設定檔」的測試）不做：那是所有欄位共用的既有 walk-up，這一輪只是寫進文件。結果：新的兩個情境在修正前的程式上各有 3 處失敗；修正後 close-stage 272 個情境以上、1,789 個檢查、0 個失敗，文字與引數解析測試通過；三個破壞版（前一次 `unknown` 不再檢查、讀不到時仍記 `kept`、回報文字拿掉 not confirmed）都被抓到。
