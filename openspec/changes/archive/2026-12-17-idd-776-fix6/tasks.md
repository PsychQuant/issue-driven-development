## 1. 測試

- [x] 1.1 依 requirement「Every round dispatches six reviewers, one of them blind and on a second model」，彙整前的檢查加上使用者層級的設定被改、設定裡被放進一個程式、`core.hooksPath` 指到的目錄（絕對路徑、家目錄開頭、沒有動）、檔名不是 ASCII 的被標記的檔、plugin 目錄之外的被標記的檔、設定沒有記錄八種情形；盲驗的 issue 檔加上七種本文（code span 裡的註解開頭、沒有關的註解、標題之前開了 HTML 區塊、行中間的 tag、行首的角括號網址、一行的註解、標題只在 code fence 裡）。測試檔帶標記 spec-example: idd-online / what the check of the two checkouts prints 與 spec-example: idd-online / what the blind reviewer's issue file holds。
- [x] 1.2 依 requirement「The spec change of an issue is written in the cloud session with spxa after the user's consent」，看 `.git/` 的那一行加上 plugin 的 checkout 裡被寫了 hook、家目錄開頭的 `core.hooksPath`、plugin 的 checkout 裡相對路徑的 `core.hooksPath`、plugin 的 checkout 讀不到或沒有設四種情形，並釘住附件目錄不還原、封存之後再跑一次 `scrub-authors`、shell 的啟動檔這三句。測試檔帶標記 spec-example: idd-online / what the check of the directory of git prints。
- [x] 1.3 依 requirement「Attachments of the issue are downloaded and checked with the plugin's script」，執行文件裡加附件目錄的那一行（加進去、被忽略、沒有目錄、加不進去），並釘住不硬加、加不進去就停、沒有 `push` 權限時不開 branch 也不 commit。測試檔帶標記 spec-example: idd-online / what the line that adds the attachment directory prints。
- [x] 1.4 依 requirement「The fix loop fixes every Blocking and In-scope fix finding until the plugin's stop rule answers stop」與「Comments of an earlier run without a branch on the remote stop the run」，釘住 Follow-up 的兩種例外與 run 自己的決定不算、判定之前就停下的那一列、因為 Rejected 而停的那一句、「第 4 節的八種」、本機已有同名 branch 時不加 `-B`、`from a local session` 的說明。測試先在沒有改過的文件上跑過，新的測試都失敗。

## 2. skill 檔

- [x] 2.1 第 1、2、3 節：沒有 `push` 權限時的附件、本機已有同名 branch、加附件目錄的那一行、`spectra` 那一小段（附件目錄的例外、`scrub-authors`、shell 的啟動檔、兩個 checkout 都看的兩行）。驗證：1.2、1.3 通過。
- [x] 2.2 第 4 節：共用的函式、凍結時記下設定、彙整前先比設定、被標記的檔怎麼列、盲驗 issue 檔的指令與說明、Follow-up 的例外、停下的那張表。驗證：1.1、1.4 通過。
- [x] 2.3 第 6 節與「停下來的地方」：`from a local session` 的說明、「第 4 節的八種」。驗證：1.4 通過。

## 3. 文件

- [x] 3.1 `plugins/issue-driven-dev/CHANGELOG.md` 說明兩個 checkout 的檢查的那幾句照這一輪的改動更新。驗證：suite idd-online-doc 通過。
