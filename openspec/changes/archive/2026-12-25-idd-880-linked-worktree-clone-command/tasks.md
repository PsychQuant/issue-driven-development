## 1. 停下時的指令

- [x] 1.1 Example「what the stop in a linked worktree prints」：`spec-preflight-early` suite 執行印出的指令本身，並從印出的資料夾再問一次 preflight；驗證：舊版失敗
- [x] 1.2 [after: 1.1] requirement「A stop in a linked worktree says how to go on」：`spec-preflight-early.sh`、`idd-all`、`idd-all-chain`；驗證：1.1 通過

## 2. clone 的位置

- [x] 2.1 Example「what create does with a given place」：`idd-clone` suite；驗證：舊版失敗
- [x] 2.2 Example「what finds a clone at a given place」：`idd-clone-cleanup`、`idd-worktree` suite；驗證：舊版失敗
- [x] 2.3 [after: 2.1, 2.2] requirement「The place of a standalone clone can be given」「The standalone clone of an escalating session」「The clones of a repository can be listed」：`idd-clone.py`、`workdirs.py`、`close-stage.py`、`idd-worktree.sh`；驗證：2.1、2.2 通過
- [x] 2.4 [after: 2.3] requirement「Every working folder of a repository can be listed」：`idd-workdirs` suite 新增指定位置的兩列；驗證：舊版失敗

- [x] 2.5 Example「which repositories keep the folder around them」：`idd-clone-cleanup`、`idd-worktree` suite；驗證：舊版失敗
- [x] 2.6 [after: 2.5] requirement「Another repository in a folder keeps the folder」「idd-close removes the clone of the issue when it can」：`workdirs.py`、`idd-clone.py`、`idd-worktree.sh`、`idd-close`；驗證：2.5 通過

## 3. 收尾

- [x] 3.1 [after: 1.2, 2.3] `references/worktree-isolation.md`、`working-tree-writers.md`、`spec-wrapper.md`、`idd-close` 與 `CHANGELOG.md`；驗證：改到的 suite 沒有新的失敗
