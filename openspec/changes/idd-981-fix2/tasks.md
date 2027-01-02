## 1. 測試

- [ ] 1.1 Example「a path is read back as git names it」：`any-path.py` 的三輪改在子資料夾、符號連結與連結裡的子資料夾跑，每個位置隨機用一種寫法；同一個寫法在子資料夾裡也有檔案；有空格的檔名另有一個讀起來相同、帶著換行的檔；比對 gate 交出的原因；驗證：改動之前就失敗
- [ ] 1.2 Example「what became of the file of the earlier rounds」：之前的報告寫成 `./guard.py` 與絕對路徑各一筆，位置本身是符號連結的檔另有一筆，類別在原因裡寫成 code span；驗證：改動之前失敗
- [ ] 1.3 Example「when the rounds go round in circles」：搬到新的檔案又回到第一個檔的舊行，兩個檔都還在，是 `no loop seen`；這一筆記下界限，改動之前就通過
- [ ] 1.4 Example「what a report says about the rounds」：從子資料夾跑，位置寫 git 的檔名，大小是整個改動的；驗證：改動之前失敗

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2, 1.4] requirement「A report shows where each round was held and whether the rounds go round」：`verifyhistory.py` 從 repo 的最上層讀 git，路徑都由同一個函式換成 git 的檔名，報告放不下的檔名不列入，原因裡的類別寫在 code span 裡；驗證：`verify-round` suite
- [ ] 2.2 [after: 2.1] `references/verify-round.md` 寫明位置用 git 的檔名，以及還收哪些寫法；驗證：與規格對照過
- [ ] 2.3 `verify-round` suite 有自己的時間上限 420 秒（`timeout` 檔）；驗證：`run-all-tests.sh` 讀它

## 3. 收尾

- [ ] 3.1 [after: 2.1] `CHANGELOG.md` 寫明可以從哪個資料夾跑，以及第 4 點由哪裡回答；驗證：文字與程式一致
