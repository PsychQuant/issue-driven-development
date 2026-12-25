## 1. 寫入端

- [x] 1.1 Example「what idd-update may write」：`idd_blocking_written` 以讀取端為準檢查一份 Current Status；驗證：`actionability-gate` 逐列斷言，55 列凍結語料的判定不變
- [x] 1.2 [after: 1.1] `/idd-update` 的樣板與 Step 3 寫明契約，Step 5 送出前檢查；驗證：`idd-update-splice` 執行 Step 5 的區塊，不符的寫法以 1 結束、沒有送出任何東西

## 2. 收尾

- [x] 2.1 [after: 1.2] `references/actionability-gate.md` 記下決定與被否決的做法，helper 註解不再把它寫成未決，`CHANGELOG.md` 列出 change；驗證：改到的 suite 0 失敗
