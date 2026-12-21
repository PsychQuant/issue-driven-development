## 1. 測試

- [x] 1.1 `check-existing-work`：`--issues-file` 的答案與不帶時相同、不逐張讀 issue、沒有 OPEN 的 issue 時不抓 PR 清單、檔案讀不了是 usage error；驗證：修改前失敗
- [x] 1.2 `idd-list-merged-work`：列表指出的已合併 PR 與 helper 直接被問時的 E3 相同；查詢不完整、沒跑、不適用三種狀態；執行 skill 檔裡的 Step 3.5 區塊；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `check-existing-work.sh --issues-file`；驗證：1.1 通過，既有斷言不變
- [x] 2.2 [after: 1.2] `pr-ref-index.py --existing-work-file`、idd-list Step 3.5 與 Step 5、契約的呼叫點表；驗證：1.2 通過
