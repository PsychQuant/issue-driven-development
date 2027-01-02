## 1. 測試

- [ ] 1.1 Example「which text counts as publishing」「when not_publishing lets the merge go on」新增的列：`publishing-workflows` suite 的 `walk.py`；驗證：在這一輪之前的程式上失敗
- [ ] 1.2 Example「when the reason advises to name the workflow」：`close-stage` suite 檢查每一種停下的原因；同一個 suite 加上略過清單、symbolic link、npm script、檔名有空格的 workflow、像資料夾清單的 script，以及改動很多檔時 git 的次數；驗證：在這一輪之前的程式上失敗
- [ ] 1.3 Example「the reason of an issue in rest mode」，以及 Example「the reason in rest mode」的新結尾：`rest-queue` suite；驗證：在這一輪之前的程式上失敗

## 2. 實作

- [ ] 2.1 [after: 1.1] requirement「Text that names a publishing command counts wherever it stands」：`lib/workflows.py` 判斷改動碰到的檔、提到檔名的檔與名稱所指的檔，行號一次算完；驗證：`publishing-workflows` suite
- [ ] 2.2 [after: 1.2] 同一條 requirement：`close-stage.py` 用一個 git 程序讀改動前後的內容，用 `git cat-file -t` 分辨資料夾，接受有空格的檔名，只在有用時建議聲明；驗證：`close-stage` suite
- [ ] 2.3 [after: 1.3] 同一條 requirement：`rest-queue.py` 記錄 issue 停下的原因時不切這一種；驗證：`rest-queue` suite
- [ ] 2.4 requirement「Open pull requests are handled before the issues」（`idd-all-rest`）寫明聲明過的例外；驗證：`rest-queue` suite 既有的 `publishes-not` 那一列

## 3. 文件

- [ ] 3.1 [after: 2.2] `config-protocol.md` 的 `not_publishing` 一節、`idd-all` 的 close stage 表、CHANGELOG；驗證：引用這幾個檔案的 suite
