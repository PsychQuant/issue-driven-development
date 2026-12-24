## 1. 測試

- [x] 1.1 Example「a report without a finding」：沒有表格時訊息說要保留表頭，兩份樣板與規則寫明同一件事；驗證：改動之前三項都失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「Verify gate parsing fails closed」：`verify-gate.py` 的訊息、`idd-verify` Step 4 的樣板與規則，`CHANGELOG.md` 列出 change；驗證：`verify-gate` suite 0 失敗
