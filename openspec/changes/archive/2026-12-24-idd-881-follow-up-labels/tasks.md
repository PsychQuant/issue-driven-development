## 1. 測試

- [x] 1.1 Example「the labels of a follow-up issue」：`gh-egress-rollout` 把 §1.2 與 residue 的指令從檔案切出來執行；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] §1.2 與 `idd-close` Step 3.6 先跑 `issue-labels.py resolve`；驗證：1.1 通過

## 3. 收尾

- [x] 3.1 [after: 2.1] `CHANGELOG.md` 加一則；驗證：改到的檔案所屬的 suite 0 失敗
