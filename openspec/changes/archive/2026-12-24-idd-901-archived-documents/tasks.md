## 1. 測試

- [x] 1.1 Example「what an archived document counts for」：六席的規則都說明不是 finding、不改寫、主規格錯才報；免除規格檢查的三種宣告沒有這一條；驗證：改動之前的程式在這幾項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「An archived change is not held against the code」：`reviewrules.py` 加一條規則；驗證：`verify-round` suite 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] `references/verify-round.md` 與 `CHANGELOG.md` 寫明；驗證：文字與程式一致
