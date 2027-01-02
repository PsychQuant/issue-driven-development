## 1. 測試

- [x] 1.1 `clarify-existing-issue`：scan 怎麼組新的正文，從 `idd-clarify` 的 Step 6 讀出來執行，找不到就失敗
- [x] 1.2 `third-party-clone`：比對 `idd-issue` 三個選項的 target 與寫入的內容、兩個 skill 在別人的 clone 要發問、在自己的 repo 用 `origin` 而不發問；stderr 剛好一行
- [x] 1.3 Example「only an absent pr_policy gives way」：`org/x` 的 `MAINTAIN` 一列，以及讀不到 fork 狀態時的警告
- [x] 1.4 Example「the run log and its neighbours」：多一欄 `pkg/a/.claude/` 裡的檔；另外在 `pkg/a` 裡執行一次
- [x] 1.5 `third-party-clone`：對方已經追蹤的設定檔會被改到

## 2. 規格與文件

- [x] 2.1 六條 requirement 只寫程式做到的範圍，並寫出已知限制
- [x] 2.2 五處文字補上 rest mode 沒有人選 direct-commit 的情況，`third-party-clone` 的文件檢查加上這五行
- [x] 2.3 `CLAUDE.md`、`usecase-routing.md` 與 `CHANGELOG.md` 寫明這個例外只剩讀不到寫入權的情況
