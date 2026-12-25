## 1. 測試

- [x] 1.1 Example「what a fix plan says was not fixed」：每一列都有檢查，包括嚴重的列、沒有原因的行、引用與 code block、較新的 plan、沒有寫入權的帳號、第二份報告；驗證：改動之前的程式在標記與原因的檢查上失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「Reviewers are told what earlier rounds settled」：`verifyhistory.py` 讀 `**Not fixed**:` 行並標記；驗證：`verify-round` suite 0 失敗
- [x] 2.2 `reviewrules.py` 寫明 `not fixed` 與附原因的 `open` 怎麼處理；驗證：同上
- [x] 2.3 [after: 2.1] `verify-round.py check` 擋下少了 `not fixed` 列的報告，`SKILL.md` 寫明由 coordinator 抄列；驗證：Example「the next report keeps a row that was not fixed」

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2] `references/verify-round.md`、`references/fix-rounds.md`、`references/spec-wrapper.md` 與 `CHANGELOG.md` 寫明；驗證：文字與程式一致
