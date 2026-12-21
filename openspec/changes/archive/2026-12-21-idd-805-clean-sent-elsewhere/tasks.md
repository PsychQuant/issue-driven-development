## 1. 測試與實作

- [x] 1.1 測試：`correction-archive` suite 加 J3（不在歸檔附近、帶換目錄的字的 git clean：19 列拒絕、7 列放行、拒絕文字）與 K（`git stash --all` 對 helper 寫出的歸檔：mode 0000 時失敗且什麼都沒收走，可讀時搬進 stash）。驗證：hook 未改時 J3 的拒絕列失敗
- [x] 1.2 [after: 1.1] `hooks/archive-read-guard.py`：`_sent_elsewhere`、`GIT_CLEAN_ELSEWHERE_REASON`，docstring 的限制清單。驗證：`bash plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh` 在 bash 5 與 /bin/bash 3.2 都是 0 失敗
- [x] 1.3 [after: 1.2] CHANGELOG 條目，限制清單與規格一致
