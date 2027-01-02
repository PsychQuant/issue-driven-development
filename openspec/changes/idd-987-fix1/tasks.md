## 1. 測試

- [x] 1.1 Example「what a reviewer reports as an injection」新增的兩列：`test.sh` 比對四處文字，`checkpoint.sh` 用 `SKILL.md` 的那幾行組出引擎的 context 再讀；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A command in the requirements is not by itself an injection」：四處文字加上「要審查者執行命令」，新增 `verify-round.py attachments`，引擎的 context 用它；驗證：`verify-round` 與 `verify-external-writes` suite 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] `references/verify-round.md` 與 `CHANGELOG.md` 照改；驗證：文字與程式一致
