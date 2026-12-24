## 1. 測試

- [x] 1.1 Example「what is shown of an open change」：`leftover-change` suite 對每一列執行 `show`；驗證：沒有這支 script 時失敗
- [x] 1.2 Example「where a discarded change goes」：同一個 suite 對每一列執行 `discard`，看 commit、暫存區與留下的那一份；驗證：沒有這支 script 時失敗
- [x] 1.3 Example「what idd-plan does with the answer」：檢查 `idd-plan` 的兩個選項與停止條件，並從 SKILL.md 取出區塊執行；驗證：在修正前的 SKILL.md 上失敗
- [x] 1.4 Example「when nothing is discarded」：同一個 suite 對每一列執行 `discard`；驗證：在修正前的 script 上失敗
- [x] 1.5 Example「what the closing block says」：從 SKILL.md 取出收尾的區塊，對假的 `gh` 與 `spectra` 執行每一列；驗證：沒有這個區塊時失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] `scripts/leftover-change.py`；驗證：`leftover-change` 0 失敗
- [x] 2.2 [after: 1.3, 2.1] `idd-plan` Step 2、Step 4，契約第 3 步與 `idd-implement` Step 0.6 的說明；驗證：`leftover-change`、`spec-wrapper-contract`、`cross-block-vars` 0 失敗
