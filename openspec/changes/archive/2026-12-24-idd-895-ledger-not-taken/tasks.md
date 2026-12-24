## 1. 測試

- [x] 1.1 Example「what apply says about an entry it does not take」：表中每一列各跑一次，連同結束碼與對照表不變；驗證：改動之前要有說明的各項都失敗，`reason` 是空的

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A round is identified by its verify report」：`apply` 把沒有採用的列寫進 `reason`；驗證：`followup-ledger` suite 0 失敗
- [x] 2.2 [after: 2.1] `idd-verify` Step 5b 與 `references/followup-ledger.md` 寫明怎麼改正，`CHANGELOG.md` 列出 change；驗證：同一個 suite 查兩處的文字
