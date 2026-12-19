測試在 `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`，檢查上方有 `spec-example: local-ci-gate / Submodules of the checked commit are initialized`。fixture 的 submodule 走 `file://`，需要的 `protocol.file.allow` 寫在 fixture 自己的 global config，閘門不設它。

## 1. 測試

- [x] 1.1 `idd-ci-gate` suite 加：含 submodule 的 commit 讀得到 submodule 裡的檔案、結束後沒有殘留的 worktree 與紀錄；submodule 裡還有 submodule；clone 裡的 submodule 資料夾被改過時，checkout 拿到的是 commit 記錄的內容；submodule 抓不到時回 4、不執行指令、訊息提到 submodule、有 LOG；沒有 `.gitmodules` 時不呼叫 `git submodule`；驗證：實作前 7 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-ci-gate.sh`：`run_group`（原 `run_command` 的 process group 處理，改成收 argv）、`init_submodules`、失敗時的 `error`；驗證：suite 全過
- [x] 2.2 [after: 2.1] `references/config-protocol.md` 的 `ci` 一節寫明 submodule 的初始化；CHANGELOG `[Unreleased]` 加一條

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate、ci-gate-stopped；驗證：皆 0 失敗
