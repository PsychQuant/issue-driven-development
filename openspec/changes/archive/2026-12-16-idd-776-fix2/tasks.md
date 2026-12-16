## 1. 測試（先寫，先看到失敗）

- [x] 1.1 依 requirement「The fix loop fixes every Blocking and In-scope fix finding until the plugin's stop rule answers stop」，改成執行會自己跑 gate 的判定指令：同一則報告再問一次、gate 沒有輸出、讀回沒有寫檔、補貼的報告取代沒讀出來的那一輪、補貼不佔輪數上限、只修 Blocking 的範圍、沒設好的 base 與範圍。測試檔帶標記 spec-example: idd-online / what the fix loop answers for a round。驗證：suite idd-online-doc 先失敗、改完通過。
- [x] 1.2 依 requirement「The report is read back unedited before the gate result counts」，加上別張 issue 的留言與沒有寫入權的作者兩種。測試檔帶標記 spec-example: idd-online / which reports the read-back gives the gate。驗證：suite 通過。
- [x] 1.3 依 requirement「The pull request says ready to merge only when the file's check of the last gate result prints ready」，加上另一個 commit 與另一則報告兩種。測試檔帶標記 spec-example: idd-online / when the pull request may say ready to merge。驗證：suite 通過。
- [x] 1.4 依 requirement「Attachments of the issue are listed and not downloaded」，加上 release asset 的網址，並和 plugin 的 `process-attachments.sh` 自己的那一行在同一段文字上比對。測試檔帶標記 spec-example: idd-online / which attachments the command lists。驗證：suite 通過。
- [x] 1.5 依 requirement「The spec change of an issue is written in the cloud session with spxa after the user's consent」，檢查連結只把 `PATH` 與 `HOME` 帶下去；對照組的 PATH 改成去掉有 `spectra` 的目錄。測試檔帶標記 spec-example: idd-online / the spectra link makes the preflight ready。驗證：suite 通過。
- [x] 1.6 依 requirement「The saved copy of the skill is compared with the repository's copy」，在測試裡建一個 repo，執行文件裡比對的那一行。測試檔帶標記 spec-example: idd-online / what the comparison of the two copies prints。驗證：suite 通過。
- [x] 1.7 依 requirement「The file lists what the gate cannot read past in a report」，把四種寫法與一個降級的詞各放進報告過真的 gate。測試檔帶標記 spec-example: idd-online / which report lines the gate cannot read past。驗證：suite 通過。

## 2. skill 檔

- [x] 2.1 第 4 節第 4 步：依 requirement「A finding that is a security vulnerability is neither fixed automatically nor made public」拿掉以位置下的定義；讀回那一行；會自己跑 gate 的判定指令；fix 與 stop 的表（使用者中途說停、結束碼 64）；拿掉連續三輪的通知與中斷後接手那一段。驗證：1.1、1.2 通過。
- [x] 2.2 第 4 節第 2、3 步：依 requirement「Every round dispatches six reviewers, one of them blind and on a second model」寫盲驗的目錄、其他五席的模型、上一輪的 Findings 表、prompt 的正本、固定規則、彙整前的三項檢查；附件的指令與說明；依 requirement「A report proposes corrections and does not apply them」改回報要列的範圍；gate 讀不過去的寫法。驗證：1.4、1.7 通過。
- [x] 2.3 第 3 節：`spectra` 連結、規格目錄怎麼找、`init-openspec` 那一列、`.git/` 的說明。驗證：1.5 通過。
- [x] 2.4 第 0、1、5、6 節與「停下來的地方」：依 requirement「Texts are posted without asking unless a listed condition holds」寫修正輪的 plan 要列的與回報要列的；比對兩份 skill 的指令與 plugin checkout 的 origin；issue 上有報告而遠端沒有 branch 時停下；印 ready 的那一行；B 的後三步與 phase；變數清單。驗證：1.3、1.6 通過。

## 3. 文件

- [x] 3.1 `plugins/issue-driven-dev/CHANGELOG.md` 的條目照這一輪的改動重寫；`docs/commands.md` 補一句。驗證：suite idd-online-doc 通過。
