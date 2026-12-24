## 1. 測試

- [x] 1.1 Example「an open PR named in Current Status」：`check-existing-work` 逐列驗證；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `check-existing-work.sh` 讀正文的那一行，E7 進入判定；驗證：1.1 通過
- [x] 2.2 [after: 2.1] `pr-issue-matching.md` 的列舉、`idd-all` Step 0.5.1 與 Phase 6 的文字、`idd-diagnose` 的模板；驗證：`actionability-gate` 的 Phase 6 測試通過

## 3. 收尾

- [x] 3.1 [after: 2.2] `CHANGELOG.md` 加一則；驗證：改到的檔案所屬的 suite 沒有新的失敗
