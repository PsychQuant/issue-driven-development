測試在 `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`（`spec-example: local-ci-gate / what is stored` 那一組）與 `scripts/tests/close-stage/scenarios.sh`（`spec-example: local-ci-gate / stored result and what the close stage does` 那一組）。

## 1. 測試

- [x] 1.1 `close-stage` suite 加兩個 scenario：結果的 `run_ids` 只有別的 run、`run_ids` 是空的，兩者都照舊跑閘門；驗證：改讀取端之前兩項失敗（舊的讀取端沿用了，閘門沒有被執行）
- [x] 1.2 `idd-ci-gate` suite：結果檔記下檢查啟動時的 run id；檢查執行中 run-state 被換成另一個 run 的，結果仍記舊的 id，新的 run 不沿用；沒有 run-state 時 `run_ids` 是空的、沒有 run 沿用；state 資料夾或 `.claude/.idd` 是符號連結時讀取端不沿用；驗證：改之前這一組失敗（讀取端沒有 run id 參數；舊的讀取端會沿用連結後面的結果）

## 2. 實作

- [x] 2.1 [after: 1.2] `idd-ci-gate.sh`：`state_directory`、`runs_now`，`store_result` 多寫 `run_ids`
- [x] 2.2 [after: 2.1] `lib/ghread.py` 的 `stored_ci_pass`：多收 `run_id`、比對 `run_ids`、逐層檢查路徑；`close-stage.py` 的 `ci_guardrail` 傳入 run-state 的 `run_id`
- [x] 2.3 [after: 2.2] `idd-all/SKILL.md` Phase 5c 第 2 道與 `references/config-protocol.md` 的條件補上這兩項

## 3. 收尾

- [x] 3.1 [after: 2.3] 在 bash 5 與 bash 3.2（放在 PATH 最前面）跑 idd-ci-gate、ci-gate-stopped、close-stage、merge-and-close-contract；驗證：皆 0 失敗
