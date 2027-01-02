## 1. 測試

- [x] 1.1 `third-party-clone` 的假 `gh` 照真的 `gh` 2.89.0 回答：HTTP 錯誤的內容印在 stdout，parent 沒有 `nameWithOwner`，只回 `--json` 要的欄位；驗證：對本機的假伺服器跑過真的 `gh`，舊的期望值接上新的假 `gh` 有 6 項失敗
- [x] 1.2 Example「whose clone it is」「the permission is missing」「no answer and an HTTP error」：`idd-config` 的 `if` 與 `idd-issue` 標題裡的條件都切出來執行；順序、唯一一次 `gh repo view` 也檢查
- [x] 1.3 Example「git does not see the configuration」：多檢查 `.local.md`，以及在 clone 的子資料夾裡執行時 git 看得到設定檔；`idd-issue` 寫的路徑與 `pr_policy`、兩個 skill 的警告與三個選項的 target 比對文字
- [x] 1.4 Example「the run log and its neighbours」：七種 ignore 規則各跑一次 carve-out
- [x] 1.5 Example「the block between the user's lines」：結尾沒有換行的那一列比對 `cksum`
- [x] 1.6 Example「whose clone the gate is in」與「only an absent pr_policy gives way」：連不上與 HTTP 錯誤分成兩列
- [x] 1.7 `clarify-existing-issue`：訊息要寫出詞庫的路徑；issue 只問一次，而且只問正文

## 2. 規格與文件

- [x] 2.1 `third-party-target`、`git-ignore-block-writer-helper`、`idd-pr-hitl-modes` 的五條 requirement 改成程式現在的行為，並寫出已知限制
- [x] 2.2 `idd-all-rest` 的「A rest run takes one path for all its issues」補上沒有人選 path 的那一種情況
- [x] 2.3 README、`CLAUDE.md`、`pr-flow.md`、`config-protocol.md`、`usecase-routing.md` 與 `docs/commands.md` 的路徑規則；驗證：`third-party-clone` 的文件檢查在修改之前有 9 項失敗
- [x] 2.4 `CHANGELOG.md`
