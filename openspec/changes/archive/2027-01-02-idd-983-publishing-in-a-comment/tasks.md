## 1. 測試

- [x] 1.1 找註解的例子，以及與 bash 解析結果的核對：新的 `publishing-workflows` suite 的 `comments.py`；驗證：改動之前失敗
- [x] 1.2 Example「which text counts as publishing」「lines of a workflow that look like a comment」「what the reason names」「when not_publishing lets the merge go on」：同一個 suite 的 `walk.py`；驗證：改動之前失敗
- [x] 1.3 close stage 的兩條路徑：`close-stage` suite 加上註解、兩層深的指令、聲明、聲明之後又改到路上的檔案、聲明寫在被追蹤的檔；驗證：改動之前失敗
- [x] 1.4 rest mode 接手 open PR：`rest-queue` suite 加一列有聲明的情況；驗證：改動之前失敗
- [x] 1.5 Example「what each reader does with a refusal」：`config-source` suite 加上 `close-stage.py`；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A workflow publishes only by text that can run」：`lib/shellcomments.py`；驗證：`publishing-workflows` suite
- [x] 2.2 [after: 1.2] 同一條 requirement：`lib/workflows.py` 在去掉註解的文字裡搜尋與跟進，回傳每一處的檔案、行號與經過的檔案；驗證：`publishing-workflows` suite
- [x] 2.3 [after: 1.3, 1.4, 1.5] 同一條 requirement 與「One check decides whether the config file may supply a command」：`close-stage.py` 的三處、`rest-queue.py` 與 `lib/configsource.py` 的說明；驗證：`close-stage`、`rest-queue`、`config-source` suite

## 3. 文件

- [x] 3.1 [after: 2.3] `config-protocol.md` 的 `not_publishing` 一節、`idd-all` 的 close stage 表與結束報告、CHANGELOG；驗證：引用這幾個檔案的 suite
