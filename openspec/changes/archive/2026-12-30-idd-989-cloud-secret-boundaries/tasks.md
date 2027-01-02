## 1. 重現

- [x] 1.1 Example「a key prefix inside an English word」：固定兩個範本原句，讓兩種掃描都檢查一般文字、含合成憑證的文字與讀不到的檔案。
- [x] 1.2 Example「a key and ordinary prose at the publish gate」：在本機測試提交訊息、加入的行、PR 標題及內文，確認修正前一般文字會誤觸安全限制。
- [x] 1.3 Example「what may stand right before a key」與「the lengths of the two long forms」：金鑰直接接在轉義字元、顏色碼、編碼過的符號、變數名稱或不合法的位元組後面；驗證：在只看英文字母的第一版上失敗（不合法的位元組只在 UTF-8 語系失敗）。
- [x] 1.4 Example「a key in a file with bytes that are no text」與「a key and ordinary prose in a comment」：不是合法 UTF-8 的新增行、後段有 NUL 的檔案，以及 `gh-egress.sh` 送出的留言；驗證：UTF-8 語系的新增行、後段的 NUL 與留言裡的金鑰，在第一版上都失敗。

## 2. 修正與驗證

- [x] 2.1 前綴前面不是母音字母時照舊，是母音時只認兩種長形式，記錄在 Unreleased。
- [x] 2.2 兩種掃描、收集新增行的那一步與 `publish-gate.sh` 讀結果的兩處都以位元組讀取。
- [x] 2.3 驗證一般文字可通過，合成憑證仍會禁止推送並留下安全限制，掃描失敗仍會阻擋。
