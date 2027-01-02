## 1. 測試

- [ ] 1.1 Example「when not_publishing lets the merge go on」改成新的兩種例外，三輪報告提過的每一種寫法各一列：`publishing-workflows` suite 的 `walk.py`；驗證：在這一輪之前的程式上失敗
- [ ] 1.2 同一條性質在真的 git 上：`close-stage` suite 從 `run` 跑第 3 輪第 1 列的三種寫法，並檢查加上的行怎麼讀出來（改名、`.gitattributes`、刪掉的行、像檔頭的行）；驗證：在這一輪之前的程式上失敗
- [ ] 1.3 Example「when the reason advises to name the workflow」新增的列：`close-stage` suite 檢查 clone 的複本；`config-source` suite 檢查清單接受 `.github/workflows/README.md`；驗證：在這一輪之前的程式上失敗

## 2. 實作

- [ ] 2.1 [after: 1.1] requirement「Text that names a publishing command counts wherever it stands」：`lib/workflows.py` 只看改動碰到的檔與加上的行，拿掉找檔名與工作名稱的部分；驗證：`publishing-workflows` suite
- [ ] 2.2 [after: 1.2] 同一條 requirement：`close-stage.py` 從 `git diff-tree` 讀加上的行，接受 `.github/workflows` 底下的每一個檔，原因寫出主工作目錄的設定檔；驗證：`close-stage` suite

## 3. 文件

- [ ] 3.1 [after: 2.2] `config-protocol.md` 的 `not_publishing` 一節、`idd-all` 的三處、CHANGELOG；requirement「Clean verify leads to merge and close」寫明例外；驗證：引用這幾個檔案的 suite
