## 1. 測試

- [x] 1.1 Example「what is shown of a run that did not finish」改過與新增的列：`checkpoint.sh`；驗證：改程式之前失敗
- [x] 1.2 Example「when a kept round is gone on with」改過與新增的列，包括把 `why` 印的指令原樣執行：同一個檔；驗證：改程式之前失敗
- [x] 1.3 Example「what starts a round from the beginning」新增的列，以及 300 則隨機 issue 的測試：同一個檔；驗證：改程式之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3] requirement「An engine run that did not finish leaves partial results, not a report」：`lib/enginerecords.py` 與 `verify-round.py` 的 `partial`、`resumable`；驗證：`verify-round` suite 0 失敗
- [x] 2.2 [after: 2.1] 同一條 requirement：`idd-verify` 拿掉 `resumeFromRunId`，只在審 commit 時問，有人在場時先問再派；驗證：`verify-round` suite 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.2] `references/verify-round.md` 與 `CHANGELOG.md` 照改；驗證：文字與程式一致
