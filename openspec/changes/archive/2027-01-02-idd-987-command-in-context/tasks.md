## 1. 測試

- [x] 1.1 Example「what a reviewer reports as an injection」：`verify-round` suite 讀 `context.md`、`codex-prompt.md`、五個 Claude 席位的 prompt 與 `SKILL.md` 的兩段文字；驗證：改動之前 12 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A command in the requirements is not by itself an injection」：`verify-round.py` 的規則分成兩種，`SKILL.md` 的 `DATA_GUARD` 與 `EW_BLOCK` 用同一句；驗證：`verify-round` 與 `verify-external-writes` suite 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] `references/verify-round.md` 與 `CHANGELOG.md` 寫明兩種規則各用在哪裡；驗證：文字與程式一致
