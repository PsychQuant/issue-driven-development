## 1. 測試

- [x] 1.1 Example「the state of a proposed correction」：`open-corrections` 逐列驗證，並照原文執行 Step 3.7 的區塊；驗證：修改前失敗（script 與步驟都不存在）

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/open-corrections.py`；驗證：1.1 通過
- [x] 2.2 [after: 2.1] `idd-close` Step 3.7、task 清單與 `--retroactive` 的表；驗證：`close-retroactive-table` 通過、`cross-block-vars` 的數字沒有變大
- [x] 2.3 [after: 1.1] `rules/issue-write-back.md` 與 `idd-implement` 的那一行；驗證：1.1 通過

## 3. 收尾

- [x] 3.1 [after: 2.2, 2.3] `CHANGELOG.md` 加一則；驗證：改到的檔案所屬的 suite 沒有新的失敗
