## 1. `record` 收哪些文字

- [x] 1.1 Example「any one line is written as it is」：`distribution-sync` 的 suite 照表把每一種文字當成回答與備註，用 `SKILL.md` 的寫法在 bash 與 zsh 各跑一次，和凍結的舊 bash 比對；驗證：改程式之前，tab、其他控制字元、`-` 開頭、不是 UTF-8 與第二個備註都失敗
- [x] 1.2 [after: 1.1] 收一行文字的規則只寫在一處；`--note` 可以給多次；驗證：1.1 的每一列都通過

## 2. 兩個指令的其他輸入

- [x] 2.1 Example「the script answers as the block did」：執行的資料夾已經被刪掉時，`record` 也在那個資料夾跑；`detect` 的三個值各以 `-` 開頭跑一次；驗證：讓 `record` 在被刪掉的資料夾裡壞掉，測試會失敗
- [x] 2.2 Example「a lost audit does not stop the close」：報告列出的答案檔都以 2 結束；驗證：改程式之前有 traceback 或送出了留言
- [x] 2.3 [after: 2.2] 答案檔缺了 `record` 要讀的東西時，一律拒絕

## 3. skill 與文件

- [x] 3.1 `idd-close` Step 6.5 的每一個值都寫成 `--name='value'`，寫明 `->` 改寫成 `→`、備註可以給多次；驗證：suite 找不到選項與值分開寫的地方
- [x] 3.2 `CHANGELOG.md` 的那一條改成實際的情況
