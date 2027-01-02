## 1. 測試

- [x] 1.1 Example「the answer for each source」新增的列：合併進 PR 的 merge commit、`null`、路徑的另一種寫法、電腦上的 git 設定；驗證：修正前的程式在這些列失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「Every plugin is installed from a released version」：`marketplace-pins.py` 看每一個 parent；驗證：對 GitHub 跑 `check`，兩項 `ok`
- [x] 2.2 README 的發版步驟、`CLAUDE.md` 與 `CHANGELOG.md`；驗證：在本機的 repo 照 README 跑過（suite「the commands of README」）
