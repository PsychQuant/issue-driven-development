## 1. 修正

- [x] 1.1 測試先寫，再改 `close-stage.py`、`stop-mode-log.py` 與規格。驗證：缺旗標的檢查在第 21 輪的程式上失敗（close-stage 6 項、stop-mode-log 4 項），改後 close-stage 943 項、stop-mode-log 125 項通過；三個突變（不檢查旗標、搬移前先移除連結、清除舊答案時切換目錄）各自讓測試失敗。

## 2. 回歸

- [x] 2.1 [after: 1.1] `run-all-tests.sh` 全部通過。
