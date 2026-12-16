## 1. 測試

- [x] 1.1 依 requirement「Attachments of the issue are downloaded and checked with the plugin's script」，執行文件裡下載、檢查與看磁碟的三行，跑的是 plugin 的 `process-attachments.sh`，`gh` 與 `curl` 換成替身（沒有附件、有檔、之後多了附件、抓不到、issue 讀不到）。測試檔帶標記 spec-example: idd-online / what the attachment lines print。驗證：suite 通過。
- [x] 1.2 依 requirement「The fix loop fixes every Blocking and In-scope fix finding until the plugin's stop rule answers stop」，加上：記錄裡沒有 commit 的回答被拒絕、回答的 `repost` 欄位（寫法讀不出來是 true，gate 自己出問題是 false）、Rejected 停下時回答帶還沒修的列數。測試檔帶標記 spec-example: idd-online / what the fix loop answers for a round。驗證：suite 通過。
- [x] 1.3 依 requirement「Every round dispatches six reviewers, one of them blind and on a second model」，兩行 Engine 與 Process Gaps 那一行過真的 gate（六席、五席、少一席、沒有那一節），檢查兩個 checkout 的那一行加上凍結前就被標記的檔，做 issue 檔的那一行加上 code fence 裡的標題，並執行 plugin 的 `close-stage.py` 看它讀不讀放在旁邊的編譯檔。測試檔帶標記 spec-example: idd-online / which reviewers lines pass the gate、spec-example: idd-online / what the check of the two checkouts prints、spec-example: idd-online / what the blind reviewer's issue file holds 與 spec-example: idd-online / which compiled files a script of the plugin loads。驗證：suite 通過。
- [x] 1.4 依 requirement「The spec change of an issue is written in the cloud session with spxa after the user's consent」，執行文件裡看 `.git/` 的那一行（沒有改動、commit、hook、設定、attributes、讀不到）。測試檔帶標記 spec-example: idd-online / what the check of the directory of git prints。驗證：suite 通過。
- [x] 1.5 依 requirement「The report is read back unedited before the gate result counts」，讀回那一行加上另一個有寫入權的帳號與讀不到 session 帳號的情形。測試檔帶標記 spec-example: idd-online / which reports the read-back gives the gate。驗證：suite 通過。
- [x] 1.6 依 requirement「A finding that is a security vulnerability is neither fixed automatically nor made public」，執行文件裡留記號的那一行，再跑判定指令（結束碼 66、什麼都不記）與 ready 那一行（not ready）。測試檔帶標記 spec-example: idd-online / what the run does in a round that holds a security vulnerability。驗證：suite 通過。
- [x] 1.7 依 requirement「The pull request says ready to merge only when the file's check of the last gate result prints ready」，帶著雲端 session 那一行的乾淨報告是 ready、同樣帶著而少一席的不是；PR 的那一句與回報的兩行要和 plugin 的 `idd-all` 逐字相同。測試檔帶標記 spec-example: idd-online / when the pull request may say ready to merge。驗證：suite 通過。
- [x] 1.8 依 requirement「The saved copy of the skill is compared with the repository's copy」，執行文件裡確認 plugin checkout 的那一行（沒動過、遠端往前了、連不到、檔被改、多了本機的 commit）。測試檔帶標記 spec-example: idd-online / where the plugin's checkout must stand。驗證：suite 通過。
- [x] 1.9 依 requirement「Comments of an earlier run without a branch on the remote stop the run」，執行文件裡那一行的四種結果，`gh` 換成替身。測試檔帶標記 spec-example: idd-online / what the run does when the issue carries reports and the remote has no branch。驗證：suite 通過。
- [x] 1.10 依 requirement「Texts are posted without asking unless a listed condition holds」與「A reviewer that returns nothing is dispatched once more before the coordinator stands in」，釘住文件裡修正輪的 plan 要核准與例外、Implementation Complete 逐列寫、Scope Changes 每一輪補、推不上去的 tag、對照表，以及沒有代審時 Process Gaps 只有 Codex 那一行。測試檔帶標記 spec-example: idd-online / when the texts are shown first 與 spec-example: idd-online / how the gate reads a report with a seat that gave nothing。驗證：suite 通過。

## 2. skill 檔

- [x] 2.1 第 0、2 節與第 4 節第 2 步：附件那一列、Diagnose 的下載、verify 每一輪的兩行檢查與 prompt 要列的路徑。驗證：1.1 通過。
- [x] 2.2 第 4 節第 3、4 步：Engine 兩行與 Process Gaps 那一行、判定指令（沒有 commit 的記錄、`repost`、安全漏洞的記號）、Rejected 的用法、fix 與 stop 的表、讀回認帳號、修正輪的 plan 要核准。驗證：1.2、1.3、1.5、1.6、1.10 通過。
- [x] 2.3 第 1、3 節：plugin checkout 的那一行、`PYTHONPYCACHEPREFIX`、先前報告的那一行、接著做的 run 怎麼數輪、看 `.git/` 的那一行。驗證：1.3、1.4、1.8、1.9 通過。
- [x] 2.4 第 5、6 節與「停下來的地方」：ready 那一行、PR 的那一句、回報的樣板、tag、對照表、`/idd-close`。驗證：1.7、1.10 通過。

## 3. 文件

- [x] 3.1 `plugins/issue-driven-dev/CHANGELOG.md` 的條目、`docs/commands.md` 的那一段與 `references/claude-code-remote-tools.md` 裡 spxa 的那一句照這一輪的改動更新。驗證：suite idd-online-doc 通過。
