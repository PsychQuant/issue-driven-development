## 1. 測試

- [x] 1.1 Example「what init and append write under a run's id」：`stop-mode-log` suite 用真的 `init`、`next`、`append` 與 Phase 4 的 `next` 區塊；驗證：改動之前失敗
- [x] 1.2 Example「when an ending is clean」與「ten starts of each mode」：同一個 suite，後者是 issue 留言裡的數字；驗證：改動之前失敗
- [x] 1.3 Example「runs compared over the same time」與「a line from before and two starts in one second」：同一個 suite，紀錄的行由測試寫；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「The stop-mode record counts every run that started」的寫入：`scripts/lib/stoplog.py`、`close-stage.py init`、`stop-mode-log.py append --run-id`、`idd-all` Phase 4 的 `next` 區塊；驗證：`stop-mode-log` suite
- [x] 2.2 [after: 1.2, 1.3] 同一條 requirement 的報表：`stop-mode-log.py summary` 與 `--hours`；驗證：`stop-mode-log` suite
- [x] 2.3 [after: 2.1] requirement「A run with a stop mode leaves a record of how its verify loop ended」：沒有 `--run-id` 的 `append` 照舊，原有的 Example 仍然成立；驗證：`stop-mode-log` suite
- [x] 2.4 [after: 2.1, 2.2] `config-protocol.md`、`working-tree-writers.md` 與 `CHANGELOG.md`；`close-stage` suite 的 `init` 不寫進執行測試的人的紀錄；驗證：`close-stage` suite（在這台機器上沒有跑，由 PR 的 CI 跑）
