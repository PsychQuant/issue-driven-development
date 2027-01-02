## 1. 測試

- [ ] 1.1 Example「why Spectra cannot be installed here」：`spectra-install` suite 檢查 Windows 那一列的新文字，並對每一列檢查訊息沒有 issue 編號；驗證：改動之前失敗
- [ ] 1.2 `spec-change-parity` 的例子加一個 Windows 平台；驗證：只改其中一版的訊息時，這個例子不同

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2] requirement「A missing Spectra command names its cause」：`spec-change.py` 與 `SpectraCommand.swift` 的 Windows 訊息一起改；驗證：`spectra-install` suite 對兩版都通過
- [ ] 2.2 [after: 2.1] `CHANGELOG.md` 一筆；驗證：寫出 change 名稱
