## 1. 測試

- [x] 1.1 Example「what a reviewer reports as an injection」新增的兩列：`checkpoint.sh` 用 `SKILL.md` 的那幾行組出審檔案時的 context，和 `lens-prompt --no-range` 的清單比對；`test.sh` 讀沒有標記的規格檢查；驗證：前一列改動之前失敗，後一列寫下已有的行為

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A command in the requirements is not by itself an injection」：`verify-round.py attachments --no-range`，`SKILL.md` 在沒有 git 範圍時帶它；驗證：`verify-round` suite 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] `references/verify-round.md` 與 `CHANGELOG.md` 照改；驗證：文字與程式一致
