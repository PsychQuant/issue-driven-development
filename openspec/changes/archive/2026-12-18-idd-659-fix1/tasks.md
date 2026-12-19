測試在 `plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh`，接在 `spec-example: local-ci-gate / The close stage accepts the gate's stored pass for the same commit and command` 那一組後面。

## 1. 測試

- [x] 1.1 `close-stage` suite 加兩個 scenario：run-state 沒有 `ci_results`、`ci_results` 是別的資料夾，兩者都照舊跑閘門；驗證：suite 通過（這兩個 scenario 與實作同時寫，沒有先看到它們失敗）

## 2. 實作

- [x] 2.1 [after: 1.1] `close-stage.py`：`init` 寫入 `ci_results`；`ci_guardrail` 收 run-state、比對位置；驗證：close-stage suite 全過
- [x] 2.2 [after: 2.1] `idd-all/SKILL.md` Phase 5c 第 2 道的條件補上這一項

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 close-stage、merge-and-close-contract；驗證：皆 0 失敗
