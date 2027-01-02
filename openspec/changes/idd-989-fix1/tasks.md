## 1. 測試

- [x] 1.1 Example「what may stand right before a key」與「the lengths of the two long forms」：加上沒有列出的廠商字樣，後面接 24 個字母與數字；驗證：接在母音後面的每一列，在修正前的程式上失敗
- [x] 1.2 Example「a key and ordinary prose at the publish gate」：新增的行換成這種金鑰，接在 `%3A` 後面；驗證：修正前的程式把它推送到測試用的 origin
- [x] 1.3 標出的那一行含有 NUL 時，除了那一行什麼都不印；驗證：修正前多一行警告

## 2. 實作與規格

- [x] 2.1 [after: 1.1, 1.2] requirement「The short API key prefix counts in three forms」：24 個字母與數字可以在金鑰的任何位置；驗證：repo 裡受 git 追蹤的檔案與全部提交訊息沒有新的誤判
- [x] 2.2 [after: 1.3] 丟掉 bash 的警告，保留 `grep` 的錯誤訊息與結束碼
- [x] 2.3 requirement 改名，並寫明全形空格不會結束網址與 home 路徑；CHANGELOG 跟著改
