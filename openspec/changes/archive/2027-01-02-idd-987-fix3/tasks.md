## 1. 測試

- [x] 1.1 Example「what a reviewer reports as an injection」新增的一列：`checkpoint.sh` 用 `SKILL.md` 的那幾行組出 context，起點是空的；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A command in the requirements is not by itself an injection」：`SKILL.md` 照輸入的種類帶 `--no-range`；驗證：`verify-round` suite 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] `CHANGELOG.md` 列出這個 change；驗證：文字與程式一致
