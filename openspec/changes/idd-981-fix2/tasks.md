## 1. 測試

- [x] 1.1 Example「a path is read back as git names it」：`any-path.py` 的三輪改在子資料夾、符號連結與連結裡的子資料夾跑，每個位置隨機用一種寫法；那個子資料夾裡另有同名的檔；有空格的檔名另有一個讀起來相同、帶著換行的檔；每五個位置有一個不寫行號；比對 gate 交出的原因；驗證：改動之前就失敗
- [x] 1.2 Example「what became of the file of the earlier rounds」：之前的報告寫成 `./guard.py` 與絕對路徑各一筆，類別在原因裡寫成 code span；驗證：改動之前失敗
- [x] 1.3 Example「when the rounds go round in circles」：搬到新的檔案又回到第一個檔的舊行，兩個檔都還在，是 `no loop seen`；這一筆記下界限，改動之前就通過
- [x] 1.4 Example「what a report says about the rounds」：從子資料夾跑，位置寫 git 的檔名，大小是整個改動的；驗證：改動之前失敗
- [x] 1.5 requirement「A report shows where each round was held and whether the rounds go round」：一張表列出 12 種寫法各指哪個檔，包括兩種讀法都有檔案、資料夾在磁碟上已經是連結、檔案本身是連結、指到 repo 外面；讀起來相同但不是同一個檔名的寫法不收，資料夾照樣收；驗證：把規則的每一步各拿掉一次，都有測試失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.4] requirement「A report shows where each round was held and whether the rounds go round」：`verifyhistory.py` 從 repo 的最上層讀 git，路徑都由同一個函式換成 git 的檔名，報告放不下的檔名不列入，原因裡的類別寫在 code span 裡；驗證：`verify-round` suite
- [x] 2.2 [after: 2.1] `references/verify-round.md` 寫明位置用 git 的檔名，以及還收哪些寫法；驗證：與規格對照過
- [x] 2.3 `verify-round` suite 有自己的時間上限 420 秒（`timeout` 檔）；驗證：`run-all-tests.sh` 讀它

## 3. 收尾

- [x] 3.1 [after: 2.1] `CHANGELOG.md` 寫明可以從哪個資料夾跑，以及第 4 點由哪裡回答；驗證：文字與程式一致
