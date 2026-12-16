## 1. 測試（先寫，先看到失敗）

- [x] 1.1 依 requirement「The fix loop fixes every Blocking and In-scope fix finding until the plugin's stop rule answers stop」，加上同一個 commit 的新報告回 stop、輪數上限、重讀同一則報告、變數沒設好時拒絕、不從目前目錄載入模組的檢查。測試檔帶標記 spec-example: idd-online / what the fix loop answers for a round。驗證：suite idd-online-doc 先失敗、改完通過。
- [x] 1.2 依 requirement「The report is read back unedited before the gate result counts」，執行文件裡讀回的那一行，`gh` 換成檔案。測試檔帶標記 spec-example: idd-online / which reports the read-back gives the gate。驗證：suite 通過。
- [x] 1.3 依 requirement「Every round dispatches six reviewers, one of them blind and on a second model」與「A reviewer that returns nothing is dispatched once more before the coordinator stands in」，把文件給的那一句與 `### Process Gaps` 放進報告過真的 gate。測試檔帶標記 spec-example: idd-online / which reviewers lines pass the gate 與 spec-example: idd-online / how the gate reads a report with a seat that gave nothing。驗證：suite 通過。
- [x] 1.4 依 requirement「Attachments of the issue are listed and not downloaded」，執行文件裡找附件的指令，`gh` 換成檔案。測試檔帶標記 spec-example: idd-online / which attachments the command lists。驗證：suite 通過。
- [x] 1.5 依 requirement「A report proposes corrections and does not apply them」與「The pull request says ready to merge only when the file's check of the last gate result prints ready」，報告加上 Proposed Corrections 過 gate，並執行文件裡印 ready 的那一行。測試檔帶標記 spec-example: idd-online / how the gate reads a report that proposes corrections 與 spec-example: idd-online / when the pull request may say ready to merge。驗證：suite 通過。
- [x] 1.6 依 requirement「The spec change of an issue is written in the cloud session with spxa after the user's consent」，檢查連結不把 token 傳下去、沒有連結時 preflight 要求安裝。測試檔帶標記 spec-example: idd-online / the spectra link makes the preflight ready。驗證：suite 通過。

## 2. skill 檔

- [x] 2.1 第 4 節：判定指令、讀回與 gate 的指令、fix 與 stop 的表、進度清單、中斷後接手。驗證：1.1、1.2 通過。
- [x] 2.2 第 4 節：附件、六席與盲驗的限制、prompt 的固定規則、代審、彙整前的檢查、歸類的三條、Proposed Corrections、報告的禁用行首；依 requirement「A finding that is a security vulnerability is neither fixed automatically nor made public」改安全漏洞的規則。驗證：1.3、1.4、1.5 通過。
- [x] 2.3 第 3 節：安裝 spxa 的指令與問使用者的那一句、命令列的四處不同、規格欠著時的寫法。驗證：1.6 通過。
- [x] 2.4 第 0、1、5、6 節與「停下來的地方」：依 requirement「Texts are posted without asking unless a listed condition holds」把 Spec tasks 與修正輪的 plan 列進 B；變數清單；ready to merge 的指令；phase 的規則；回報要列的。驗證：suite 通過。

## 3. 文件

- [x] 3.1 `plugins/issue-driven-dev/CHANGELOG.md` 的條目移到 Changed 並補上這一輪的改動；`docs/commands.md` 補一句；已封存 change 的 `tasks.md` 第 3.1 項更正驗證說明。驗證：suite idd-online-doc 通過。
