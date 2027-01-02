## 1. 測試

- [x] 1.1 Example「what is shown of a run that did not finish」改過與新增的列：`checkpoint.sh`；驗證：「不說可以接著做」的新情形改程式之前失敗，兩個上限寫下已有的行為
- [x] 1.2 Example「which engine gets a folder for its results」改過與新增的列：同一個檔執行 `SKILL.md` 判斷版本的那幾行；驗證：寫下已有的行為
- [x] 1.3 Example「when a kept round is gone on with」新增的列，checkout 的八種狀態各用真的 `history` 準備兩輪再問：同一個檔；驗證：改程式之前失敗
- [x] 1.4 Example「what starts a round from the beginning」改過與新增的列，隨機測試加一種改掉標記名稱的：同一個檔；驗證：改程式之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.3, 1.4] requirement「An engine run that did not finish leaves partial results, not a report」：`verify-round.py history` 記下輸入比不比對得出來，`partial` 與 `resumable` 照它決定；`lib/enginerecords.py` 只算 lens 席次，標記只有隨機字元可以不同；驗證：`verify-round` suite 0 失敗
- [x] 2.2 [after: 2.1] 同一條 requirement：`resumable` 的回答不含席次寫的文字，探針資料夾裡的變動也算；驗證：`verify-round` suite 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.2] `references/verify-round.md`、`SKILL.md` 的說明與 `CHANGELOG.md` 照改；驗證：文字與程式一致
