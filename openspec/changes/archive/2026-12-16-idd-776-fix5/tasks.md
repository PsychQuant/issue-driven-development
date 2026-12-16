## 1. 測試

- [x] 1.1 依 requirement「Attachments of the issue are downloaded and checked with the plugin's script」，執行文件裡看附件目錄的那一行（沒有東西、有還沒 commit 的檔、已經 commit、讀不到），並釘住第一個 commit 帶上目錄、二進位附件算疑慮、每一則留言都抓這三句。測試檔帶標記 spec-example: idd-online / what the line for the attachment directory prints。
- [x] 1.2 依 requirement「The saved copy of the skill is compared with the repository's copy」，執行文件裡確認 plugin checkout 的那一行的五種回答，以及記下與比對 HEAD 的兩行（沒動、被移動、沒有記錄）。測試檔帶標記 spec-example: idd-online / where the plugin's checkout must stand 與 spec-example: idd-online / whether the plugin's checkout moved since the run started。
- [x] 1.3 依 requirement「Every round dispatches six reviewers, one of them blind and on a second model」，盲驗的 issue 檔加上七種本文（四個反引號的 fence 裡有三個反引號的一行、fence 裡又一行開 fence 的寫法、HTML 註解裡的標題、標題後面多了字、兩行 Current Status、區塊後面還有二級標題、區塊後面是更深的標題），彙整前的檢查加上 hook、設定、attributes 與另一個 clone 四種情形，並釘住被改過的先前報告怎麼處理。測試檔帶標記 spec-example: idd-online / what the blind reviewer's issue file holds 與 spec-example: idd-online / what the check of the two checkouts prints。
- [x] 1.4 依 requirement「The spec change of an issue is written in the cloud session with spxa after the user's consent」，看 `.git/` 的那一行加上使用者層級的設定被改、`core.hooksPath` 指到的目錄多了檔、兩者都沒變三種情形。測試檔帶標記 spec-example: idd-online / what the check of the directory of git prints。
- [x] 1.5 依 requirement「Texts are posted without asking unless a listed condition holds」與「The pull request says ready to merge only when the file's check of the last gate result prints ready」，釘住文件裡沒有核准的修正輪 plan 的下一步、抓到附件時清單第 3 項的寫法、只修 Blocking 的 PR 要寫的那一句、第 0 節的新列與「停下來的地方」最後一項。測試檔帶標記 spec-example: idd-online / when the texts are shown first 與 spec-example: idd-online / when the pull request may say ready to merge。

## 2. skill 檔

- [x] 2.1 第 0、2、3 節：停下時不 push 的那一列、附件目錄的那一行與由誰 commit、清單第 3 項、看 `.git/` 的那一行。驗證：1.1、1.4、1.5 通過。
- [x] 2.2 第 1、4 節：plugin checkout 的五種回答、記下與比對 HEAD 的兩行、彙整前的檢查、盲驗 issue 檔的指令、被改過的先前報告、fix 那一列。驗證：1.2、1.3 通過。
- [x] 2.3 第 5、6 節與「停下來的地方」：PR 樣板的那一句、最後一項改回原文、第 6 節的說明與不同之處的清單。驗證：1.5 通過。

## 3. 文件

- [x] 3.1 `plugins/issue-driven-dev/CHANGELOG.md` 與 `docs/commands.md` 的兩句話照這一輪的改動更新。驗證：suite idd-online-doc 通過。
