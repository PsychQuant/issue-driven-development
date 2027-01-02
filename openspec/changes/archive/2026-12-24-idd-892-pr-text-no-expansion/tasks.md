## 1. 測試

- [x] 1.1 Example「the text the model writes reaches the pull request as it stands」：`cloud-session` 把 Phase 5 的三個 placeholder 填入 shell 會執行的文字，雲端與本機各跑一次；驗證：改之前六個放進去的指令全部執行，三段文字都沒有原樣到 PR

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-all/SKILL.md` Phase 5：摘要、follow-up、標題各用一個加引號的 heredoc；改掉已經不成立的註解；驗證：1.1 通過

## 3. 收尾

- [x] 3.1 [after: 2.1] `CHANGELOG.md` 列出 change；驗證：讀到 `idd-all/SKILL.md` 的 suite 與改之前的結果相同
