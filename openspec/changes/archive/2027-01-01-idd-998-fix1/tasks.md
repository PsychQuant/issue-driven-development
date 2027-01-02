## 1. 測試

- [x] 1.1 Example「the answer for each source」新增的列：`marketplace-pins` suite 逐列比對整行輸出與結束碼，並檢查多個項目、另一個 plugin 名稱、沒有 git、`GIT_DIR` 已設定；驗證：修正前的程式在新增的列失敗
- [x] 1.2 Example「the commit and its tag」新增的一項：本機留著上次的 tag 時，README 的指令失敗而且什麼都不推；驗證：同一個 suite

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「Every plugin is installed from a released version」：`marketplace-pins.py` 讀 repository 的 ref 與預設 branch 的歷史來判斷；驗證：對 GitHub 跑 `check`，現在的兩項 `ok`，7.1.0 與 0.2.1 之後的 commit `wrong`
- [x] 2.2 [after: 1.2] requirement「A release moves the entry and its tag together」：README 寫明先刪掉本機的 tag；驗證：suite 0 失敗
