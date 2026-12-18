測試在 `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`（`spec-example: local-ci-gate / The gate stores its result beside the run state`）與 `scripts/tests/close-stage/scenarios.sh`（`spec-example: local-ci-gate / The close stage accepts the gate's stored pass for the same commit and command`）。

## 1. 測試

- [x] 1.1 `idd-ci-gate` suite：有 state 資料夾時 pass 與 fail 都寫入、雜湊等於 `status` 印的、時間是 UTC、`git status` 看不到、檔案不含指令、第二次 run 取代第一次；沒有資料夾時不建立；資料夾是連結時不寫；設定在 run 中被改時不寫；驗證：實作前 5 項失敗
- [x] 1.2 `close-stage` suite（`fake-ci-gate.py` 多回答 `status`）：PR path 與 direct-commit path 各一個「沿用、閘門沒有再跑」；commit 不同、指令雜湊不同、結果是 fail、早於這次 run、時間在未來、不是 JSON、不是物件、是連結、`status` 回 3 或 10、`status` 沒有雜湊時都照舊跑閘門；驗證：實作前 6 項失敗，既有的 2,300 多項不變

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-ci-gate.sh`：`store_result`；驗證：idd-ci-gate suite 全過
- [x] 2.2 [after: 1.2] `scripts/lib/ghread.py` 的 `stored_ci_pass`，`close-stage.py` 的 `ci_guardrail` 多一個 `since` 參數、兩個呼叫點；驗證：close-stage suite 全過
- [x] 2.3 [after: 2.2] `idd-all/SKILL.md` 的 Phase 4.5、Phase 5c 第 2 道與已知限制；`references/config-protocol.md`；CHANGELOG `[Unreleased]`

## 3. 收尾

- [x] 3.1 [after: 2.3] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate、close-stage、merge-and-close-contract，以及讀 `idd-all/SKILL.md` 的 suite；驗證：皆 0 失敗
