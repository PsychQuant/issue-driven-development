## 1. idd-implement

- [x] 1.1 Example「what Step 0.35 answers for a cluster」：區塊帶整份清單，逐張判完，有一張停下就以 1 結束；驗證：`actionability-gate` 用假的 `gh` 執行檔案裡的區塊，八種清單的結果都對
- [x] 1.2 [after: 1.1] gate 的那一段放在兩行標記之間，仍與其他副本逐字相同；驗證：逐位元組比對改取標記之間的內容，並斷言迴圈不指派 gate 的變數
- [x] 1.3 [after: 1.1] 整份清單在 tree-lock、issue 清單解析與 Implementation Plan 之前判完；驗證：同一個 suite 比對位置

## 2. 收尾

- [x] 2.1 [after: 1.2, 1.3] `references/actionability-gate.md` 不再說只看第一張，`references/batch-and-cluster.md` 寫明 cluster 怎麼停，`CHANGELOG.md` 列出 change；驗證：改到的 suite 0 失敗
