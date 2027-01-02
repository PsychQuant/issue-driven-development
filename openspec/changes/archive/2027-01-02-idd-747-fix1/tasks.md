## 1. 測試（先寫，先看到失敗）

- [x] 1.1 Example「what an update that is cut short leaves」：suite `spectra-current`，假的 `npm` 像真的一樣先拿走 package，並在下載時對 script 送 SIGTERM 與 SIGKILL、另外開一個 run；驗證：修正前的程式上失敗
- [x] 1.2 Example「which command the entries of PATH lead to」：專案裡的 `spxa`、repo 裡名叫 `spectra` 的檔、沒有東西的相對項目；驗證：同上
- [x] 1.3 Example「what happens to a copy that npm installed」新增的列：以 1 結束的新版、Spectra 大版本不同、只在旁邊的資料夾能跑、裝不回去；兩個 run 同時跑時檢查真的有一個更新了；驗證：同上
- [x] 1.4 Example「when the hidden desktop app is named」新增的列：pnpm 的 `spxa`、版本管理工具的 shim、自己的 `spectra`；驗證：同上
- [x] 1.5 Example「where the update is called」：契約比對整句，三個 skill 都在該步驟的範圍裡找；驗證：把契約或 skill 改壞時失敗
- [x] 1.6 Example「what the spec preflight of Phase 0 does」新增的兩列：suite `spec-preflight-early`；驗證：修正前的程式上失敗
- [x] 1.7 Example「what the message adds in a cloud session」：suite `spectra-install`，在雲端與不在雲端各問一次 preflight，並核對訊息點名的那一小節；驗證：同上

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4] `scripts/spectra-current.sh`；驗證：suite 0 失敗，用 bash 3.2 跑也一樣；用真的 npm、自己寫的 package 與本機 registry 再跑一次
- [x] 2.2 [after: 1.5] `references/spec-wrapper.md` 第 1 步，`idd-all` Step 3b.0 與 `idd-implement` Step 0.6 各一句
- [x] 2.3 [after: 1.6] `scripts/spec-preflight-early.sh`
- [x] 2.4 plugin 的 README 與 `CHANGELOG.md`
- [x] 2.5 [after: 1.7] `scripts/spec-change.py` 與它的 Swift 版本
- [x] 2.6 [after: 1.7] `references/claude-code-remote-tools.md` 的「Spectra's command」一小節，README 指過去
