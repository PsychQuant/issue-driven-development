## 1. 測試與實作

- [x] 1.1 測試：`correction-archive` suite 加九列（四列與 git clean 無關的指令要放行、四列要擋、一列限制），以及歸檔附近仍讀整行的一列。驗證：hook 未改時四列放行的失敗
- [x] 1.2 [after: 1.1] `hooks/archive-read-guard.py`：`_segments`；拒絕文字與 docstring。驗證：suite 在 bash 5 與 /bin/bash 3.2 都是 0 失敗；把 skill、reference、rule 的每個 code block 當成一個指令餵給 hook，沒有一個被擋
- [x] 1.3 [after: 1.2] CHANGELOG 條目與限制清單
