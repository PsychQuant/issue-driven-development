## 1. Verify

- [x] 1.1 requirement「The diff-freshness gate reads the reviewed source again」、Example「what the freshness gate compares」：閘門帶齊要讀的值，讀不到 head 時停下，比對不上以非 0 結束；驗證：`verify-diff-freshness` suite 對應的檢查在舊的 SKILL.md 上失敗
- [x] 1.2 requirement「A changed file whose content the diff does not show is shown or named」與「The cross-model seat gets everything in one message」、Example「which content a prompt shows or names」：`show-text` 補內容，兩種 prompt 點名補不了的；驗證：`verify-round` suite 對應的檢查在舊程式上失敗

## 2. 附件

- [x] 2.1 requirement「Attachments can be kept on this machine」、Example「which python3 finds the place in the body」：沒有 `## Current Status` 時不用 parser，有的時候依 PATH 找；驗證：`attach-upload` suite o8 在舊程式上失敗
- [x] 2.2 Example「the setting of the main folder counts in a folder made from it」：主資料夾要是同一個 repository 的工作樹，找不到對應的資料夾時停下；驗證：`attach-upload` suite n17、n18、n19、n21 在舊程式上失敗
- [x] 2.3 Example「what a tracked setting changes」：被追蹤的設定檔只能更嚴；驗證：`attach-upload` suite p1 到 p4、p8、p9 在舊程式上失敗

## 3. 文件

- [x] 3.1 `references/verify-round.md`、`references/verify-profiles.md`、`references/config-protocol.md`、`rules/process-attachments.md` 與 `CHANGELOG.md` 寫明以上的改變
