## 1. 測試

- [ ] 1.1 Example「which text counts as publishing」「what the reason names」「when not_publishing lets the merge go on」「when the reason speaks of not_publishing」：`publishing-workflows` suite 的 `walk.py`；驗證：在這一輪之前的程式上失敗
- [ ] 1.2 Example「a change of the mode only」，以及 close stage 兩條路徑的完整原因、迴圈裡的測試改成執行那個 script、資料夾、沒有被採用的設定檔：`close-stage` suite；驗證：在這一輪之前的程式上失敗
- [ ] 1.3 Example「the reason in rest mode」：`rest-queue` suite 檢查狀態與報告都有完整的原因；驗證：在這一輪之前的程式上失敗
- [ ] 1.4 Example「what each reader does with a refusal」（`local-ci-gate`）：`close-stage` suite 跑 `run` 的那一列加上標記，`config-source` suite 檢查完整路徑

## 2. 實作

- [ ] 2.1 [after: 1.1] requirement「Text that names a publishing command counts wherever it stands」：刪掉 `lib/shellcomments.py` 與它的測試，`lib/workflows.py` 搜尋整個檔案，寫出全部行號，並判斷這次改動碰到的檔案；驗證：`publishing-workflows` suite
- [ ] 2.2 [after: 1.2, 1.4] 同一條 requirement：`close-stage.py` 用既有的 `changed_paths` 找出改到的檔案，原因寫出設定檔的完整路徑；驗證：`close-stage` 與 `config-source` suite
- [ ] 2.3 [after: 1.3] 同一條 requirement：`rest-queue.py` 不再截斷留給人的 PR 的原因；驗證：`rest-queue` suite

## 3. 文件

- [ ] 3.1 [after: 2.2] `config-protocol.md` 的 `not_publishing` 一節、`idd-all` 的 close stage 表、CHANGELOG；驗證：引用這幾個檔案的 suite
