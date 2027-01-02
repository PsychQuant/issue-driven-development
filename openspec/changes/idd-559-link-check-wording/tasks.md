## 1. 測試

- [x] 1.1 Example「what the link check reports」的新列：`spec-change` 加一個只有 base 有非 UTF-8 路徑的 repo；驗證：讓程式略過 base 的解碼錯誤時，這一項失敗
- [x] 1.2 Example「markers in submodules」的新列（第 66 列）：物件被拿掉，由 replace ref 提供另一個；驗證：讓程式認得 replace ref 時，這一項失敗
- [x] 1.3 Example「a top level whose name is not valid UTF-8」：在 0xFF 結尾的目錄裡跑三個子指令，檔案系統不接受這種名稱時印出略過；驗證：讓程式以嚴格的 UTF-8 讀頂層目錄時，這一段失敗
- [x] 1.4 第 49 列的註解寫「a code other than 0 or 1」，守衛不變；第 52、54 列的守衛與註解已經是這樣

## 2. 說明

- [x] 2.1 [after: 1.1, 1.2, 1.3] `CHANGELOG.md` 一筆
