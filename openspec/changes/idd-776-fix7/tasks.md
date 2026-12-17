## 1. 測試

- [x] 1.1 依 requirement「Every round dispatches six reviewers, one of them blind and on a second model」，彙整前的檢查加上：目標 repo 與 plugin 的 checkout 裡被忽略的檔、`__pycache__/`、使用者的設定不列出沒被追蹤的檔時的新檔、是連結的 hook 與 hook 目錄、`.git/info/exclude`、使用者的忽略檔與 attributes 檔（預設位置與設定指到的）。盲驗的 issue 檔加上九種本文（單獨一行的圖、收尾了的 HTML 區塊、緊接在標籤開頭那一行底下的標題、區塊之後與之前的 Setext 標題、區塊裡空行之後的分隔線、行中間開了沒收尾的元素、不是元素的角括號）。執行凍結的那一行、問 git 選項的那一行，以及三種啟動 plugin script 的方式。測試檔帶標記 spec-example: idd-online / what the check of the two checkouts prints、spec-example: idd-online / what the blind reviewer's issue file holds、spec-example: idd-online / how a script of the plugin is started、spec-example: idd-online / what the line that records the freeze prints 與 spec-example: idd-online / what the line that asks git for its options prints。
- [x] 1.2 依 requirement「The spec change of an issue is written in the cloud session with spxa after the user's consent」，看 `.git/` 的那一行加上記錄之後才寫進 exclude 的一行、是連結的 hook、使用者的忽略檔三種情形；執行看 plugin checkout 的那一行（八種情形）；釘住三行的順序與 `scrub-authors` 排在它們之後。測試檔帶標記 spec-example: idd-online / what the check of the directory of git prints 與 spec-example: idd-online / what the line for the plugin's checkout prints after a spectra command。
- [x] 1.3 依 requirement「The saved copy of the skill is compared with the repository's copy」與「The report is read back unedited before the gate result counts」，plugin 的 checkout 站在哪裡的那一行加上被忽略的 `.pyc`、`__pycache__/`、不列出沒被追蹤的檔時的新檔；執行讀帳號的那一行。測試檔帶標記 spec-example: idd-online / where the plugin's checkout must stand 與 spec-example: idd-online / what the line for the account of the session prints。
- [x] 1.4 依 requirement「The file lists what the gate cannot read past in a report」，每一種報告都先接上雲端 session 的 `### Process Gaps` 那一節再交給 gate，期望值照 gate 的回答改；另加「沒有那一節的同一則報告」。測試檔帶標記 spec-example: idd-online / which report lines the gate cannot read past。
- [x] 1.5 依 requirement「The fix loop fixes every Blocking and In-scope fix finding until the plugin's stop rule answers stop」、「Comments of an earlier run without a branch on the remote stop the run」與「Attachments of the issue are downloaded and checked with the plugin's script」，釘住停下的那張表不再寫「照上一列」、判定之前就停下的一輪的 phase、Follow-up 第二種例外的三句、沒有 commit 就停和原版差在哪裡、重來時舊的 branch、沒有 `push` 權限時先查的三項。測試先在沒有改過的文件上跑過，新的測試都失敗。

## 2. skill 檔

- [x] 2.1 第 0、1、2 節：沒有 commit 就停的那一句、變數與環境變數、plugin script 的啟動方式、問 git 選項的那一行、讀帳號的那一行、沒有 `push` 權限時先查什麼、重來時舊的 branch、每一個 `git status` 的寫法。驗證：1.3、1.5 通過。
- [x] 2.2 第 3 節：比對設定的函式、看 plugin checkout 的那一行、三行的順序、`scrub-authors` 的位置、家目錄的說明。驗證：1.2 通過。
- [x] 2.3 第 4、5 節與「停下來的地方」：凍結的那一行、盲驗 issue 檔的指令與說明、彙整前的檢查與它的說明、Follow-up 的第二種例外、停下的那張表、phase 的規則、「Current Status 怎麼換」、「第 4 節的九種」。驗證：1.1、1.4、1.5 通過。

## 3. 文件

- [x] 3.1 `plugins/issue-driven-dev/CHANGELOG.md` 與 `docs/commands.md` 補上前幾輪與這一輪加進來而沒有寫到的行為。驗證：suite idd-online-doc 與 docs-catalog-sync 通過。
