## 1. 測試

- [x] 1.1 Example「what a download leads to」：新的 `idd-route-wrapper` suite 用假的 `curl` 與 `gh` 執行每一列；驗證：在修正前的 wrapper 上失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-route-wrapper.sh`；驗證：`idd-route-wrapper` 0 失敗
- [x] 2.2 [after: 2.1] `CLAUDE.md` 寫明怎麼記 SHA-256，`README.md` 與 `CHANGELOG.md`；驗證：suite 檢查 `CLAUDE.md` 有這個欄位
