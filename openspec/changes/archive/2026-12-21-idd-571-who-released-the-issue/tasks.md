## 1. 測試

- [x] 1.1 `rest-queue` suite：例子「the account that released an issue」的每一列、判定表多一個輸入後的 2048 種組合；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `lib/intent.py` 放共用的事件讀法，`rest-queue.py` 的查詢與判定表用它；驗證：上述測試通過，`close-stage` suite 照舊通過
- [x] 2.2 [after: 2.1] `idd-all` SKILL 的 Rest mode 表 `outsider` 一列與報告的類別說明；驗證：`rest-queue` suite 的 skill 區塊通過
