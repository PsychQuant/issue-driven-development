測試在 `plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh`，檢查上方有 `spec-example: idd-worktree-isolation / submodules at create`。fixture 的 submodule 走 `file://`，需要的 `protocol.file.allow` 寫在 fixture 自己的 global config。

## 1. 測試

- [x] 1.1 `idd-worktree` suite 加：一層與兩層的 submodule 有內容；第二次 create 不動已經有內容的 submodule；舊的 worktree 補上內容；`update=none` 只警告；抓不到時 exit 6、stdout 沒有路徑、這次建的 worktree 與 branch 收回、原本就在的保留；沒有 `.gitmodules` 時不呼叫 `git submodule`；cleanup 的拒絕與移除；驗證：實作前 17 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-worktree.sh`：`missing_submodules`、`init_submodules`、`submodule_only_work`，create 與 cleanup 接上；驗證：suite 全過
- [x] 2.2 [after: 2.1] `references/worktree-isolation.md` 的 create、cleanup 與結束碼表；`references/pr-flow.md` 的範例不再用管線吃掉結束碼；CHANGELOG

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-worktree；驗證：皆 0 失敗
