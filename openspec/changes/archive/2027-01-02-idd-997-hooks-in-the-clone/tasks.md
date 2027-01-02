## 1. 測試

- [x] 1.1 Example「what create does with the hooks of the main folder」：帶過去的 hook 真的會跑，不能帶的每一種情形都說出原因；驗證：`idd-clone-hooks` suite 對應的檢查在舊的 `idd-clone.py` 上失敗
- [x] 1.2 Example「what hooks says about a folder」：clone、linked worktree、rest mode 的資料夾、主資料夾，以及三個 skill 在 push 之前的呼叫；驗證：同一個 suite，在舊程式與舊的 SKILL.md 上失敗
- [x] 1.3 Example「cleanup of a clone with hooks」：`cleanup` 刪掉 clone，而且不跑 `reference-transaction` 與 `post-index-change`；驗證：同一個 suite

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「The git hooks of the main folder in the clone of an issue」：`create` 四個條件都成立才設 `core.hooksPath`，印一行 `hooks:`，沿用的 clone 不改設定；驗證：`idd-clone-hooks`、`idd-clone` suite 通過
- [x] 2.2 [after: 1.2] 同一個 requirement：`hooks --cwd` 與三個 skill 的呼叫，報告照抄那一行；驗證：`idd-clone-hooks`、`cross-block-vars`、`gh-egress-rollout` suite 通過
- [x] 2.3 [after: 1.3] 同一個 requirement：`cleanup` 的 `git update-ref` 與比對用的 git 指令關掉 hook；驗證：`idd-clone-hooks`、`idd-clone-cleanup` suite 通過

## 3. 文件

- [x] 3.1 `idd-clone.py` 檔頭、`references/worktree-isolation.md`、`idd-all` 的 rest 一節與 `CHANGELOG.md` 寫明規則與使用者會注意到的改變
