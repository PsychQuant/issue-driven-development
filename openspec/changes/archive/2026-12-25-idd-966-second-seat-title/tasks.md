## 1. 測試

- [x] 1.1 Example「the title of the row and the result」：gate 讀到第二種 title 回 `process_gaps: true`，close stage 對這種報告停下；驗證：`verify-gate` 與 `close-stage` suite 對應的檢查在舊程式上失敗
- [x] 1.2 第二種 title 不算額度用完：`only_quota_gap` 是 false，`--accept-report` 停下；驗證：`verify-gate` 與 `close-stage` suite 0 失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「Verify gate parsing fails closed」：兩種 title 放在 `scripts/lib/quotaseat.py`，`verify-gate.py` 用它；檔頭說明、`idd-verify`、`idd-all`、`references/verify-round.md` 說法一致，`CHANGELOG.md` 列出 change；驗證：`verify-gate` suite 0 失敗
