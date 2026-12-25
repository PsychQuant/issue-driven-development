## 1. 測試

- [x] 1.1 Example「a look at the name that fails」：`close-stage/scenarios.sh` 的五個情況；驗證：四個在改動前有失敗的檢查
- [x] 1.2 Example「a descriptor that does not close」：`stop-mode-log/test.sh`；驗證：在改動前失敗
- [x] 1.3 Example「reset and init remove the answer file」：`close-stage/scenarios.sh`；驗證：在改動前失敗
- [x] 1.4 Example「a round that does not match, and a stored reason」與「what append writes」新增的一列：`stop-mode-log/test.sh`；驗證：在改動前失敗
- [x] 1.5 `next` 區塊「不要再跑一次」那句：`stop-mode-log/test.sh`

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4] requirement「A run with a stop mode leaves a record of how its verify loop ended」：`close-stage.py`、`stop-mode-log.py`、SKILL.md Phase 6
- [x] 2.2 [after: 1.3] requirement「A rest run keeps its review flag」：寫入的清單加上答案檔

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2] `CHANGELOG.md` 列出 change
