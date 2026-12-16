## 1. 測試

- [x] 1.1 依 requirement「The fix loop fixes every Blocking and In-scope fix finding until the plugin's stop rule answers stop」，加上：回答帶上一輪的列數與 commit、同一則報告換了 commit 再問被拒絕、原版的判定回答不認得的形狀時結束碼 65、放在判定旁邊的編譯檔不被讀、讀回失敗的報告被拒絕而之後讀得到時照判。測試檔帶標記 spec-example: idd-online / what the fix loop answers for a round。驗證：suite idd-online-doc 在修正前的文件上失敗、改完通過。
- [x] 1.2 依 requirement「Every round dispatches six reviewers, one of them blind and on a second model」，執行文件裡檢查兩個 checkout 的那一行（十種情形）與做 issue 檔的那一行（三種情形）。測試檔帶標記 spec-example: idd-online / what the check of the two checkouts prints 與 spec-example: idd-online / what the blind reviewer's issue file holds。驗證：suite 通過。
- [x] 1.3 依 requirement「The spec change of an issue is written in the cloud session with spxa after the user's consent」，執行文件裡把 `.spectra/` 寫進 exclude 的那一行，比對跑與不跑時 `git status` 印的。測試檔帶標記 spec-example: idd-online / what git shows after spxa wrote its own directory。驗證：suite 通過。
- [x] 1.4 依 requirement「A finding that is a security vulnerability is neither fixed automatically nor made public」，Example 的每一列對文件那一段的文字各有一項檢查。測試檔帶標記 spec-example: idd-online / what the run does in a round that holds a security vulnerability。驗證：suite 通過。
- [x] 1.5 依 requirement「Comments of an earlier run without a branch on the remote stop the run」，Example 的每一列對文件那一項的文字各有一項檢查，並確認本機 branch 的例外不在了。測試檔帶標記 spec-example: idd-online / what the run does when the issue carries reports and the remote has no branch。驗證：suite 通過。
- [x] 1.6 依 requirement「The file lists what the gate cannot read past in a report」，把小寫複數、清單項目、文件給的那一句、FAIL 報告多一行計數、只有 Follow-up 的 FAIL 報告各過真的 gate。測試檔帶標記 spec-example: idd-online / which report lines the gate cannot read past。驗證：suite 通過。
- [x] 1.7 依 requirement「The report is read back unedited before the gate result counts」與「Texts are posted without asking unless a listed condition holds」，釘住文件裡讀回失敗不跑判定指令、不補貼、之後可以再讀，以及修正輪的 plan、PR 本文與 Current Status 要列的。測試檔帶標記 spec-example: idd-online / which reports the read-back gives the gate 與 spec-example: idd-online / when the texts are shown first。驗證：suite 通過。

## 2. skill 檔

- [x] 2.1 第 4 節第 4 步：判定指令（空檔、換了 commit、結束碼 65、不讀編譯檔、`to_fix_prev`）、讀回失敗的處理、補貼的條件、fix 與 stop 的表、安全漏洞那一段。驗證：1.1、1.4、1.7 通過。
- [x] 2.2 第 4 節第 2、3 步：做 issue 檔的那一行、先前每一輪的 Findings 表、六席的模型、固定規則、檢查兩個 checkout 的那一行、Follow-up 的例外、gate 讀不過去的寫法。驗證：1.2、1.6 通過。
- [x] 2.3 第 3 節：`env -i` 的說明、確認過的 spxa 版本、`.spectra/` 那一行。驗證：1.3 通過。
- [x] 2.4 第 0、1、5、6 節：兩處和原版不同的地方、`PLUGIN_HEAD`、issue 上有先前報告而遠端沒有 branch 的那一項、PR 本文的 Fix rounds 那一行、Scope Changes、回報要列的。驗證：1.5、1.7 通過。

## 3. 文件

- [x] 3.1 `plugins/issue-driven-dev/CHANGELOG.md` 的條目照這一輪的改動更新。驗證：suite idd-online-doc 通過。
