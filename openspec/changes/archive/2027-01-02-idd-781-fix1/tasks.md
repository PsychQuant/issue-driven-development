## 1. `detect`

- [x] 1.1 Example「the script answers as the block did」：`distribution-sync` 的 suite 加上被刪掉的資料夾當 `--cwd`、相對與空的 `--cwd`、不存在的 `--cwd`、不是號碼的 issue、不是 `OWNER/REPO` 的 repository、檔名多到一次指令放不下的 `bin/`，以及改到兩個外掛的 commit；驗證：改程式之前，除了最後一項都失敗，每一項都和凍結的舊 bash 比對
- [x] 1.2 [after: 1.1] `detect` 只拒絕沒有換掉的 placeholder；每個檔案各跑一次 `grep`；驗證：1.1 的每一項與舊的 bash 相同

## 2. `record`

- [x] 2.1 Example「the audit of each choice」：五種型態各跑一次 `held` 與使用者自己的話；驗證：使用者自己的話在改程式之前失敗，`held` 原本就正確，缺的是測試
- [x] 2.2 Example「a lost audit does not stop the close」：不能用的值在問 GitHub 之前以 2 結束，包含手寫的答案檔與不是 UTF-8 的文字；印出來的指令遇到單引號不會斷開；驗證：改程式之前有 traceback 或送出了留言
- [x] 2.3 [after: 2.1, 2.2] `--choice` 收使用者自己的話；每一個參數都認 placeholder

## 3. skill 與文件

- [x] 3.1 Example「placeholders stop the two commands」：每一個收文字的參數各留一個 placeholder 跑一次；驗證：`--note`、`--mention-attested` 在改程式之前照樣送出
- [x] 3.2 `idd-close` Step 6.5 寫明使用者用自己的話回答時怎麼記、沒有東西要同步之後接 Step 6.7、`--cwd` 的作用；Step 4 的那一行印出 issue 號碼；驗證：`distribution-sync` 與 `close-cloud` 的 suite
- [x] 3.3 `skill-size` 的 requirement 改成只說檢查看得到的；Example「the reason has to be that of this limit」加上只改數字的一列；驗證：`skill-size` 的 suite
- [x] 3.4 `CHANGELOG.md`、`close-retroactive.md` 與 `resolve-plugin-candidates.sh` 的註解改成實際的情況
