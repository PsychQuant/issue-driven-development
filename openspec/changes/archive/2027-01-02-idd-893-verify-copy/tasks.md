## 1. 測試

- [x] 1.1 Example「the copy the reviewers work in」，含 hook、symbolic link、shallow checkout、複本不見或屬於別的 head：`verify-round` suite
- [x] 1.2 run 停止或已記錄時的 `settle-merge`：`rest-queue` suite
- [x] 1.3 PR 開出之前與之後的 `## Plan Aborted`、`## Open change`：`rest-queue` suite
- [x] 1.4 年齡讀成 0 的舊格式鎖：`idd-tree-lock` suite
- [x] 1.5 被拒絕的設定檔有 `verify_copy`：`config-source` suite

## 2. 實作

- [x] 2.1 [after: 1.1, 1.5] `verify-round.py`、`lib/reviewrules.py`
- [x] 2.2 [after: 1.2] `close-stage.py`
- [x] 2.3 [after: 1.3] `lib/openpr.py`
- [x] 2.4 [after: 1.4] `idd-tree-lock.sh`、`idd-clone.py` 的訊息
- [x] 2.5 `config-protocol.md`、`verify-round.md`、CHANGELOG
