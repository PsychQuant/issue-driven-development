測試在 `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`，檢查上方有 `spec-example: local-ci-gate / A submodule checkout is its own repository`。

## 1. 測試

- [x] 1.1 `idd-ci-gate` suite 加真的 submodule fixture（上層 repo 加一個 submodule，`.git` 是檔案）：指令在 submodule 的 commit 的 checkout 裡執行、結束後沒有殘留的 worktree；沒設定回 3；只有上層 repo 有設定時回 3 且不執行；submodule 自己的設定被追蹤或 group 可寫時回 4；`--separate-git-dir` 與 submodule 的 linked worktree 回 4 且訊息寫「use a separate clone」；驗證：實作前 5 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-ci-gate.sh` 的 `repo_roots`：三個條件成立時回 submodule 自己的根目錄；不支援型態的訊息改寫；驗證：suite 全過，既有的「submodule at .claude」仍回 4
- [x] 2.2 [after: 2.1] `references/config-protocol.md` 的 `ci` 一節寫明三種根目錄；CHANGELOG `[Unreleased]` 加一條

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate、ci-gate-stopped；驗證：皆 0 失敗
