## 1. 測試

- [x] 1.1 Example「which verdict fits a round without a Blocking row」：`verify-round` suite 逐列跑 `check`；驗證：改動之前 PASS 加高於 LOW 的 In-scope fix 那幾項失敗
- [x] 1.2 Example「where the verified tag goes」新增的兩列：`auto-tag` suite 以 FAIL、以沒有判定跑 Step 4.5 的區塊；驗證：改動之前兩項都失敗
- [x] 1.3 Example「which verify FAIL lets a root go on」：`run-route` suite 逐列跑 chain 的 dispatch，並跑 Phase 3 與 Phase 4 的區塊；驗證：改動之前往下跑的那幾列失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A report is checked before it is posted」：`verify-round.py check` 拒絕；驗證：`verify-round` 與 `verify-gate` suite 0 失敗
- [x] 2.2 [after: 1.2] requirement「The verified tag of a run led by idd-all stays local」：Step 4.5 的區塊停下；驗證：`auto-tag` suite 0 失敗
- [x] 2.3 [after: 1.3] requirement「A verify FAIL without a Blocking finding does not halt its root」：chain 的 Phase 2 到 Phase 4；驗證：`run-route` 與 `verify-gate` suite，只有需要 zsh 的項目失敗

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2, 2.3] Step 4、Step 5a、Step 5c、三份 reference 與 `CHANGELOG.md` 寫明同一條規則；驗證：文字與程式一致
