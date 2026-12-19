測試在 `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`（`spec-example: local-ci-gate / status answers without running anything`）與 `scripts/tests/ci-preflight/test.sh`（`spec-example: local-ci-gate / idd-all checks the gate's configuration before it implements`）。

## 1. 測試

- [x] 1.1 `idd-ci-gate` suite 加 `status`：有指令時回 0、印指令的雜湊、指令沒有執行、沒有新的閘門資料夾與 worktree；沒設定回 3；remote 回 10；設定有誤或被追蹤回 4；submodule checkout 回 0；帶 `--commit` 與未知的子命令回 4；驗證：實作前 `status` 是用法錯誤（4）
- [x] 1.2 新 suite `ci-preflight`：兩個 stage 對 configured、remote、沒設定（attended、unattended、雲端）、閘門錯誤的那一行與結束碼；引數遺失回 2 且沒有處置行；`idd-all` 的 Step 0.65、Phase 2.9、rest mode 與 Phase 5c 的文字；驗證：實作前 37 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-ci-gate.sh`：`status` 子命令；驗證：idd-ci-gate suite 全過
- [x] 2.2 [after: 1.2] `scripts/ci-preflight.sh`；驗證：ci-preflight suite 的 script 區段通過
- [x] 2.3 [after: 2.2] `idd-all/SKILL.md`：Step 0.65、Phase 2.9、rest mode 第 1 步、Phase 4.5 的一句、Phase 5c 的 24 小時說明；驗證：ci-preflight suite 全過
- [x] 2.4 [after: 2.3] `references/config-protocol.md` 寫 `status`；CHANGELOG `[Unreleased]` 加一條

## 3. 收尾

- [x] 3.1 [after: 2.4] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate、ci-preflight、ci-gate-stopped，以及讀 `idd-all/SKILL.md` 的 suite；驗證：皆 0 失敗
