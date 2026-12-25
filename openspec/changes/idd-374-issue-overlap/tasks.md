## 1. 程式

- [x] 1.1 Example「the batch of three」與「what is said of each」寫成 `scripts/tests/issue-overlap/test.sh`，另測路徑寫法、雜項檔、連鎖、假造的行；驗證：`issue-overlap` suite 0 失敗
- [x] 1.2 [after: 1.1] 新增 `scripts/issue-overlap.py`；驗證：同上

## 2. Skill 與文件

- [x] 2.1 [after: 1.2] `idd-all` 的〈開始之前：指到同一批檔案的 issue〉與 `idd-implement` Step 0.36；驗證：suite 把兩個區塊抽出來照原樣執行
- [x] 2.2 三個 reference、`CLAUDE.md`、`idd-all-chain`、`docs/` 的說明一致；驗證：suite 確認沒有文字再把 `/idd-all #N #M --pr` 寫成一個 cluster PR
- [x] 2.3 `CHANGELOG.md` 列出 change；驗證：讀過改到的 skill 的 suite 與 `origin/main` 的結果相同
