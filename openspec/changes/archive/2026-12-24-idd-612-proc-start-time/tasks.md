## 1. 測試

- [x] 1.1 Example「what the lock records where /proc can be read」：`idd-tree-lock` 的 fixture 24 用假的 `/proc`；驗證：在修正前的 script 上失敗
- [x] 1.2 Example「acquire where the two sources differ」：同一個 fixture 的六列；驗證：在修正前的 script 上失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] `idd-tree-lock.sh` 的讀取、記錄與比對，`worktree-isolation.md` 的說明；驗證：`idd-tree-lock` 0 失敗
