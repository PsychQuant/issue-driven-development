## 1. 測試（都在 `stop-mode-log` suite）

- [ ] 1.1 Example「a fix answer whose record cannot be written」：跑 Phase 4 的 `next` 區塊，紀錄的路徑是符號連結；驗證：改動之前失敗
- [ ] 1.2 Example「what init and append write under a run's id」新增的列：別張 issue 的 id、run-state 不見了、FIFO 與符號連結、巢狀很深的一行；驗證：除了 run-state 不見了那一列，改動之前都失敗
- [ ] 1.3 Example「when an ending is clean」新增的列：降級的 verify、`early` 與 `exhaustive-blocking` 留下一筆 LOW；這三列寫下現在的算法，改動之前就通過
- [ ] 1.4 Example「runs compared over the same time」新增的列：`--hours` 不算沒有 `start` 的 run、最後一行算數、有結束的 run 不算被取代；驗證：在複本裡把這三條各改壞，測試都失敗
- [ ] 1.5 Example「a line from before and two starts in one second」新增的 run：只有 `fix`、沒有 `start`；驗證：改動之前失敗
- [ ] 1.6 suite 開頭清掉雲端 session 的環境變數；驗證：設了 `CLAUDE_CODE_REMOTE` 時，改動之前有兩項失敗

## 2. 實作

- [ ] 2.1 [after: 1.1] `idd-all` Phase 4 `next` 區塊的註解與警告；`init` 記不了開始時的訊息也說 run 照樣往下走
- [ ] 2.2 [after: 1.2] `stoplog.py` 的讀法、`append` 核對 repo 與 issue、`summary` 讀不到紀錄時的訊息
- [ ] 2.3 [after: 1.5] `summary` 印出沒有 `start` 的 run 的 to-fix 數，並寫「被取代，或 run-state 已經不在」
- [ ] 2.4 [after: 2.1, 2.2, 2.3] `config-protocol.md`、`CHANGELOG.md`、`stop-mode-log.py` 開頭的說明與 `rest-queue.py` 的註解
